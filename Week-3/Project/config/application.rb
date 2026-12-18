require "rails"
require "active_record/railtie"
require "action_controller/railtie"

Bundler.require(*Rails.groups)

module DealerDashboardApi
  class Application < Rails::Application
    config.load_defaults 8.1
    config.api_only = true
    config.eager_load = false

    # Keep cached values in memory, in every environment (tests too), so caching can be tested.
    config.cache_store = :memory_store
  end
end

Rails.application.initialize!
