require_relative "boot"

require "rails"
# Pick the frameworks you want:
# TenantScopeMiddleware is loaded before the application boot.
require_relative "../app/middleware/tenant_scope_middleware"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module OmniModa
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.

    # Locale and time zone for the Brazilian market.
    config.time_zone = "America/Sao_Paulo"
    config.i18n.available_locales = [ :"pt-BR", :en ]
    config.i18n.default_locale = :"pt-BR"
    config.i18n.fallbacks = [ :en ]
    config.rails_i18n.enabled_modules = %i[locale pluralization]

    # Number of labels in the public suffix of the base domain. Keep 1 for
    # example.com / localhost; set TLD_LENGTH=2 for domains like omnimoda.com.br.
    config.action_dispatch.tld_length = ENV.fetch("TLD_LENGTH", 1).to_i

    config.middleware.use TenantScopeMiddleware

    # ViewComponent previews power the Lookbook design-system browser in local envs.
    if Rails.env.local?
      config.view_component.previews.paths << Rails.root.join("spec/components/previews")
      config.view_component.previews.default_layout = "lookbook_preview"
    end

    # Row-Level Security policies and pgvector columns do not round-trip through
    # schema.rb, so the database structure is kept in db/structure.sql.
    config.active_record.schema_format = :sql

    config.generators do |g|
      g.orm :active_record, primary_key_type: :uuid, migration: true
      g.test_framework :rspec, fixture: false, view_specs: false, helper_specs: false,
                       routing_specs: false, request_specs: true
      g.fixture_replacement :factory_bot, dir: "spec/factories"
      g.helper false
      g.assets false
      g.system_tests nil
    end
  end
end
