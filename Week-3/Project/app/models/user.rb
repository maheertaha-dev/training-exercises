class User < ActiveRecord::Base
  # Adds password= (hashes it with bcrypt) and authenticate(password).
  has_secure_password

  belongs_to :dealer

  # A signed login token. It stops working after 1 day, or as soon as the password changes.
  generates_token_for :auth, expires_in: 1.day do
    password_digest
  end

  validates :email, presence: true, uniqueness: true
end
