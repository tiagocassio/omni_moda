require "spec_helper"

# Always run the suite against the test database, even when the process
# environment is development (for example inside the compose web container).
ENV["RAILS_ENV"] = "test"
require_relative "../config/environment"

abort("The Rails environment is running in production mode!") if Rails.env.production?

require "rspec/rails"
require "webmock/rspec"
require "shoulda/matchers"
require "view_component/test_helpers"

Rails.root.glob("spec/support/**/*.rb").sort_by(&:to_s).each { |file| require file }

begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

RSpec.configure do |config|
  config.fixture_paths = [ Rails.root.join("spec/fixtures") ]
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

  config.include FactoryBot::Syntax::Methods
  config.include ActiveSupport::Testing::TimeHelpers
  config.include ActiveJob::TestHelper
  config.include ViewComponent::TestHelpers, type: :component

  # CurrentAttributes leak between examples unless reset explicitly.
  config.after do
    Current.reset
  end

  # The Rails query cache is not tenant-aware, and these tests switch tenant
  # contexts inside a single example, so the cache is disabled per example.
  config.around do |example|
    ActiveRecord::Base.uncached { example.run }
  end
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end
