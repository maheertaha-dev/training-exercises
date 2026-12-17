class Car < ActiveRecord::Base
  has_many :inspections

  validates :make, :model, presence: true
  validates :price, numericality: { greater_than: 0 }
end
