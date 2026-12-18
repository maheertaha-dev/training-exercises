ENV["RAILS_ENV"] = "test"
require_relative "../config/application"
require "rspec/rails"

# Build a fresh test database from db/schema.rb before the tests run.
ActiveRecord::Schema.verbose = false
load Rails.root.join("db/schema.rb")

RSpec.configure do |config|
  config.use_transactional_fixtures = true

  # Start every test with an empty cache.
  config.before { Rails.cache.clear }
end

# Helpers shared by the request specs.
module AuthHelpers
  def create_user(dealer, email: "#{dealer.name.parameterize}@example.com")
    User.create!(dealer: dealer, email: email, password: "secret123")
  end

  def auth_headers(user)
    { "Authorization" => "Bearer #{user.generate_token_for(:auth)}" }
  end

  # Counts the SQL queries run inside the block.
  def count_queries(&block)
    count = 0
    counter = ->(*, payload) { count += 1 unless %w[SCHEMA TRANSACTION].include?(payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end

RSpec.configure { |config| config.include AuthHelpers }
