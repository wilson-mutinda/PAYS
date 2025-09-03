class Payment < ApplicationRecord

  # validations
  validates :item, presence:true
  validates :phone, presence:true
  validates :amount, presence:true
end
