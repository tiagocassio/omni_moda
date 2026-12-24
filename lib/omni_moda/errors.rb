# frozen_string_literal: true

module OmniModa
  module Errors
    class MissingTenantScope < StandardError; end
    class UnknownEventType < StandardError; end
  end
end
