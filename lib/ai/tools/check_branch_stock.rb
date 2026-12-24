# frozen_string_literal: true

module Ai
  module Tools
    class CheckBranchStock < BaseTool
      def call
        current_tenant = require_tenant!
        product_id = options[:product_id].to_s.strip.presence
        raise InvalidArgumentsError, "product_id is required" if product_id.blank?
        return payload(found: false, product_id: product_id, branch_id: branch_id_option, variants: []) unless valid_uuid?(product_id)

        effective_branch_id = branch_id_option
        result = QueryBus.ask(
          Ai::Queries::BranchStock,
          tenant: current_tenant,
          product_id: product_id,
          branch_id: effective_branch_id,
          scope: ProductVariant.where(tenant_id: current_tenant.id)
        )

        payload(
          found: result.variants.any?,
          product_id: product_id,
          branch_id: effective_branch_id,
          total_available: result.total_available,
          variants: result.variants
        )
      end
    end
  end
end
