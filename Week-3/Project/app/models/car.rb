class Car < ActiveRecord::Base
  # touch: when a car is saved, the dealer's updated_at changes too.
  # The dashboard cache key uses the dealer's updated_at, so the cache expires.
  belongs_to :dealer, touch: true
  has_many :offers

  validates :make, :model, presence: true
  validates :price, numericality: { greater_than: 0 }
  validates :status, inclusion: { in: %w[available sold] }
end
