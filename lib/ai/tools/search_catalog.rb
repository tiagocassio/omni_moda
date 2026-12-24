# frozen_string_literal: true

module Ai
  module Tools
    class SearchCatalog < BaseTool
      DEFAULT_LIMIT = 5

      def call
        current_tenant = require_tenant!
        query = options[:query].to_s.strip
        category = options[:category].to_s.strip.presence
        limit = options[:limit].to_i
        limit = DEFAULT_LIMIT if limit <= 0
        limit = limit.clamp(1, 20)

        result = QueryBus.ask(
          Ai::CatalogRetriever,
          tenant: current_tenant,
          branch: branch,
          branch_id: branch_id_option,
          query: query,
          category: category,
          limit: limit,
          scope: current_tenant.products.active
        )

        payload(
          query: query,
          category: category,
          count: result.products.size,
          match_type: result.match_type,
          exact_match: result.exact_match,
          products: result.products.map { |product| product_payload(product) }
        )
      end
    end
  end
end
