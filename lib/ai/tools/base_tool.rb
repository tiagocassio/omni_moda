# frozen_string_literal: true

module Ai
  module Tools
    class Error < StandardError; end
    class InvalidArgumentsError < Error; end
    class UnknownToolError < Error; end

    class BaseTool
      def self.call(**kwargs)
        new(**kwargs).call
      end

      def initialize(context: nil, tenant: nil, branch: nil, conversation: nil, message: nil,
                     agent_run: nil, **options)
        @context = context
        @tenant = tenant || context_value(:tenant)
        @branch = branch || context_value(:branch)
        @conversation = conversation || context_value(:conversation)
        @message = message || context_value(:message)
        @agent_run = agent_run || context_value(:agent_run)
        @options = options.symbolize_keys
      end

      def call
        raise NotImplementedError
      end

      private

      attr_reader :tenant, :branch, :conversation, :message, :agent_run, :options

      def context_value(key)
        return unless @context

        if @context.is_a?(Hash)
          @context[key] || @context[key.to_s] || @context[key.to_sym]
        elsif @context.respond_to?(key)
          @context.public_send(key)
        end
      end

      def require_tenant!
        raise Error, "a tenant is required for tool execution" if tenant.nil?

        tenant
      end

      def branch_id_option
        value = options[:branch_id].to_s.presence
        return value if value.present? && valid_uuid?(value)

        branch&.id
      end

      def valid_uuid?(value)
        value.to_s.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i)
      end

      def payload(hash)
        ActiveSupport::HashWithIndifferentAccess.new(hash)
      end

      def product_payload(product)
        variants = product.product_variants.to_a
        priced = variants.map(&:price_cents).compact
        payload(
          id: product.id,
          name: product.name,
          slug: product.slug,
          description: product.description,
          category: product.category,
          tags: product.tags,
          price_range_brl: price_range_brl(priced),
          available_stock: variants.sum(&:available_stock),
          in_stock: variants.any?(&:in_stock?),
          variants: variants.map { |variant| variant_payload(variant) }
        )
      end

      def variant_payload(variant)
        payload(
          id: variant.id,
          sku: variant.sku,
          color: variant.color,
          size: variant.size,
          branch_id: variant.branch_id,
          price_cents: variant.price_cents,
          price_brl: ProductVariant.format_brl(variant.price_cents),
          stock_total: variant.stock_total,
          stock_reserved: variant.stock_reserved,
          available_stock: variant.available_stock,
          in_stock: variant.in_stock?
        )
      end

      def price_range_brl(prices)
        return nil if prices.empty?
        return ProductVariant.format_brl(prices.first) if prices.one?

        "#{ProductVariant.format_brl(prices.min)} – #{ProductVariant.format_brl(prices.max)}"
      end
    end
  end
end
