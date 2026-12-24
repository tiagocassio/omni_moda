# frozen_string_literal: true

module Ai
  module Tools
    class RequestVirtualTryOn < BaseTool
      def call
        require_tenant!
        product, variant = resolve_product_and_variant
        return payload(success: false, found: false, error: "product not found") if product.nil?

        channel = options[:channel].presence || conversation&.channel.presence || "storefront"
        external_user_id = options[:external_user_id].presence ||
          options[:external_customer_reference].presence ||
          conversation&.external_user_id.presence
        branch = resolve_branch(variant)
        consent = active_consent(channel: channel, external_user_id: external_user_id, branch: branch)

        if consent.nil?
          ask_for_opt_in(product: product, variant: variant)
          return payload(
            success: false,
            found: true,
            consent_required: true,
            requires_consent: true,
            product_id: product.id,
            product_name: product.name,
            sku: variant&.sku,
            message: I18n.t("ai.responses.try_on_consent_required", product: product.name)
          )
        end

        result = request_try_on(product: product, variant: variant, branch: branch, consent: consent,
                                channel: channel, external_user_id: external_user_id)
        if result.success
          job = result.try_on_job
          payload(
            success: true,
            found: true,
            consent_required: false,
            try_on_job_id: job.id,
            job_id: job.id,
            status: job.status,
            provider: job.provider,
            product_id: product.id,
            product_name: product.name,
            sku: variant&.sku,
            consent_version: consent.consent_version,
            expires_at: job.expires_at&.iso8601
          )
        else
          payload(
            success: false,
            found: true,
            consent_required: result.error.to_s.match?(/consent/i),
            error: result.error,
            product_id: product.id,
            sku: variant&.sku
          )
        end
      end

      private

      def resolve_product_and_variant
        scope = ProductVariant.where(tenant_id: tenant.id)
        variant_id = options[:variant_id].presence || options[:product_variant_id].presence
        if variant_id.present?
          return [ nil, nil ] unless valid_uuid?(variant_id)

          variant = scope.find_by(id: variant_id)
          return [ nil, nil ] if variant.nil?

          return [ variant.product, variant ]
        end

        sku = options[:sku].to_s.strip.upcase.presence
        if sku.present?
          branch_id = branch_id_option
          matches = scope.where("UPPER(sku) = ?", sku).order(created_at: :asc).to_a
          variant = matches.find { |item| item.branch_id == branch_id } || matches.first
          return [ nil, nil ] if variant.nil?

          return [ variant.product, variant ]
        end

        product_id = options[:product_id].presence
        if product_id.present?
          return [ nil, nil ] unless valid_uuid?(product_id)

          product = Product.where(tenant_id: tenant.id).find_by(id: product_id)
          return [ nil, nil ] if product.nil?

          return [ product, product.product_variants.order(created_at: :asc).first ]
        end

        raise InvalidArgumentsError, "sku, variant_id or product_id is required"
      end

      def resolve_branch(variant)
        branch || variant&.branch || conversation&.branch || tenant.headquarters_branch
      end

      def active_consent(channel:, external_user_id:, branch:)
        return nil if external_user_id.blank?

        scope = TryOnConsent.active.where(
          tenant_id: tenant.id,
          channel: channel,
          external_user_id: external_user_id
        )
        scope = scope.where(branch_id: branch.id) if branch.present?
        scope.recent.first
      end

      def ask_for_opt_in(product:, variant:)
        return if conversation.nil?

        CommandBus.dispatch(
          Messaging::Commands::SendOutboundMessage,
          conversation: conversation,
          content: I18n.t("try_on.messages.consent_request", product: product.name, sku: variant&.sku.to_s),
          sender_name: I18n.t("try_on.sender_name"),
          metadata: {
            "try_on_consent_request" => true,
            "source" => "ai_agent",
            "agent_run_id" => agent_run&.id
          }.compact
        )
      rescue ActiveRecord::RecordInvalid, Pundit::NotAuthorizedError => e
        Rails.logger.warn("try_on.consent_request_failed conversation_id=#{conversation&.id} error=#{e.message}")
      end

      def request_try_on(product:, variant:, branch:, consent:, channel:, external_user_id:)
        CommandBus.dispatch(
          TryOn::Commands::RequestTryOn,
          tenant: tenant,
          branch: branch,
          conversation: conversation,
          product: product,
          product_variant: variant,
          try_on_consent: consent,
          source_photo: options[:source_photo] || options[:photo],
          external_user_id: external_user_id,
          channel: channel,
          consent_version: options[:consent_version],
          retention_hours: options[:retention_hours],
          metadata: { "source" => "ai_agent", "agent_run_id" => agent_run&.id }.compact
        )
      end
    end
  end
end
