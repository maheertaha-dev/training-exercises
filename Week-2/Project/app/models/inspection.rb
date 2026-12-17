class Inspection < ActiveRecord::Base
  belongs_to :car

  validates :inspector_name, presence: true
  validates :status, inclusion: { in: %w[passed failed] }
  validates :mileage, numericality: { greater_than_or_equal_to: 0 }
end
