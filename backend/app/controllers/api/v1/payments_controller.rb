class Api::V1::PaymentsController < ApplicationController

  # create_payment
  def create_payment
    begin
      # payment_params
      # item_param
      item_param = payment_params[:item].to_s.gsub(/\s+/, '').downcase
      if item_param.blank?
        render json: { errors: { item: "Item is needed!"}}, status: :unprocessable_entity
        return
      else
        item_param = item_param.to_s.gsub(/\s+/, '').capitalize
      end

      # amount_param
      amount_param = payment_params[:amount]
      if amount_param.blank?
        render json: { errors: { amount: "Amount is needed!"}}, status: :unprocessable_entity
        return
      else
        if amount_param <= 0
          render json: { errors: { amount: "Amount cannot be below 1 shillings"}}, status: :unprocessable_entity
          return
        else
          amount_param = amount_param
        end
      end

      # phone_param
      phone_param = payment_params[:phone].to_s.gsub(/\s+/, '')
      if phone_param.blank?
        render json: { errors: { phone: "Phone is required!"}}, status: :unprocessable_entity
        return
      else
        # phone_format
        phone_format = /\A(2451|2547)\d{8}\z/
         unless phone_param.match?(phone_format)
          render json: { errors: { phone: "Invalid phone format!"}}, status: :unprocessable_entity
          return
         else
          phone_param = phone_param.to_s.gsub(/\s+/, '')
         end
      end

      # create_payment
      created_payment = Payment.create(
        item: item_param,
        amount: amount_param,
        phone: phone_param,
        status: "Pending"
      )

      if created_payment
        # send stk_push
        mpesa = MpesaService.new
        mpesa_response = mpesa.stk_push(
          amount_param,
          phone_param,
          created_payment.id.to_s,
          "Sending STK Push"
        )

        if mpesa_response
          created_payment.update(
            checkout_request_id: mpesa_response['CheckoutRequestID'],
            status: "Processing..."
          )
        end
        render json: { message: "Processing...", response: mpesa_response }, status: :ok
      else
        render json: { error: "Error creating payment!"}, status: :unprocessable_entity
      end
    rescue => e
      render json: { error: "Something went wrong!", message: e.message }, status: :internal_server_error
    end
    
  end

  # mpesa_callback
  def mpesa_callback
    begin
      callback_data = JSON.parse(request.body.read)

      stk_callback = callback_data['Body']['stkCallback']

      result_code = stk_callback['ResultCode']
      checkout_request_id = stk_callback['CheckoutRequestID']

      if result_code == 0
        callback_metadata = stk_callback['CallbackMetadata']['Item']

        metadata = {}
        callback_metadata.each do |item|
          metadata[item['Name']] = item['Value']          
        end

        mpesa_receipt = metadata['MpesaReceiptNumber']
        raw_date = metadata['TransactionDate'].to_s
        transaction_date = DateTime.strptime(raw_date, '%Y%m%d%H%M%S')


        payment = Payment.find_by(
          checkout_request_id: checkout_request_id
        )

        if payment
          payment.update!(
            mpesa_receipt_number: mpesa_receipt,
            status: "Completed",
            transaction_date: transaction_date
          )
          render json: { message: "Successful Payment"}, status: :ok
        else
          render json: { error: "Payment not found!"}, status: :not_found
        end
      end
    rescue => e
      render json: { error: "Something went wrong!", message: e.message }, status: :internal_server_error
    end
    
  end

  # privately hold payment_params
  private
  
  def payment_params
    params.require(:payment).permit(:item, :amount, :phone, :status)
  end

end
