class Order < ActiveRecord::Base
  belongs_to :offer
  belongs_to :car

  validates :amount, numericality: { greater_than: 0 }
end
