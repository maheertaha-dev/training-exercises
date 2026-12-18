class Offer < ActiveRecord::Base
  # touch: an offer change touches the car, which touches the dealer.
  belongs_to :car, touch: true
  has_one :order

  validates :amount, numericality: { greater_than: 0 }
  validates :status, inclusion: { in: %w[pending accepted] }
end
