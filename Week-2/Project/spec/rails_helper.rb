ENV["RAILS_ENV"] = "test"
require_relative "../config/application"
require "rspec/rails"

# Build a fresh test database from db/schema.rb before the tests run.
ActiveRecord::Schema.verbose = false
load Rails.root.join("db/schema.rb")

RSpec.configure do |config|
  config.use_transactional_fixtures = true
end
