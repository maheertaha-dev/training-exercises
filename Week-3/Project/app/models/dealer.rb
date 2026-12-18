class Dealer < ActiveRecord::Base
  has_many :users
  has_many :cars

  validates :name, presence: true
end
