# frozen_string_literal: true

module Ai
  module Tools
    # Strict allowlisted registry. The LLM may only invoke these deterministic
    # tools; it never receives a raw SQL or shell capability.
    class Registry
      TOOLS = {
        "lookup_product_by_sku" => {
          klass: LookupProductBySku,
          description: "Looks up an exact product variant by SKU and returns its real-time price and available stock.",
          parameters: {
            type: "OBJECT",
            properties: {
              sku: { type: "STRING", description: "Exact product SKU." },
              branch_id: { type: "STRING", description: "Optional branch UUID for branch-scoped stock." }
            },
            required: [ "sku" ]
          }
        },
        "search_catalog" => {
          klass: SearchCatalog,
          description: "Searches the active catalog using hybrid vector and keyword retrieval.",
          parameters: {
            type: "OBJECT",
            properties: {
              query: { type: "STRING", description: "Customer search text." },
              category: { type: "STRING", description: "Optional product category filter." },
              limit: { type: "INTEGER", description: "Maximum number of products (1-20)." }
            },
            required: [ "query" ]
          }
        },
        "check_branch_stock" => {
          klass: CheckBranchStock,
          description: "Returns real-time available stock per size/color and branch for a product.",
          parameters: {
            type: "OBJECT",
            properties: {
              product_id: { type: "STRING", description: "Product UUID." },
              branch_id: { type: "STRING", description: "Optional branch UUID." }
            },
            required: [ "product_id" ]
          }
        },
        "get_storefront_links" => {
          klass: GetStorefrontLinks,
          description: "Returns storefront, WhatsApp and Instagram Direct links for a product.",
          parameters: {
            type: "OBJECT",
            properties: {
              product_id: { type: "STRING", description: "Product UUID." },
              branch_id: { type: "STRING", description: "Optional branch UUID." }
            },
            required: [ "product_id" ]
          }
        },
        "request_human_handoff" => {
          klass: RequestHumanHandoff,
          description: "Hands the conversation off to a human sales attendant.",
          parameters: {
            type: "OBJECT",
            properties: {
              reason: { type: "STRING", description: "Why a human is needed." }
            },
            required: []
          }
        },
        "reserve_stock" => {
          klass: ReserveStock,
          description: "Reserves stock for a product variant through the inventory command, never mutating stock directly.",
          parameters: {
            type: "OBJECT",
            properties: {
              sku: { type: "STRING", description: "Product variant SKU." },
              variant_id: { type: "STRING", description: "Optional product variant UUID." },
              quantity: { type: "INTEGER", description: "Units to reserve (default 1)." },
              branch_id: { type: "STRING", description: "Optional branch UUID." },
              ttl_minutes: { type: "INTEGER", description: "Reservation TTL in minutes." }
            },
            required: []
          }
        },
        "check_reservation_status" => {
          klass: CheckReservationStatus,
          description: "Returns the current status, expiry and availability of a stock reservation.",
          parameters: {
            type: "OBJECT",
            properties: {
              reservation_id: { type: "STRING", description: "Reservation UUID." }
            },
            required: []
          }
        },
        "create_pix_checkout" => {
          klass: CreatePixCheckout,
          description: "Creates a pending order with Pix payment for a product variant using a stock reservation.",
          parameters: {
            type: "OBJECT",
            properties: {
              sku: { type: "STRING", description: "Product variant SKU." },
              variant_id: { type: "STRING", description: "Optional product variant UUID." },
              quantity: { type: "INTEGER", description: "Units to purchase (default 1)." },
              customer_name: { type: "STRING", description: "Customer name." },
              customer_contact: { type: "STRING", description: "Customer phone or handle." }
            },
            required: []
          }
        },
        "request_virtual_try_on" => {
          klass: RequestVirtualTryOn,
          description: "Requests a virtual try-on only after checking active LGPD consent; when consent is missing it asks for explicit opt-in instead of creating a job.",
          parameters: {
            type: "OBJECT",
            properties: {
              sku: { type: "STRING", description: "Product variant SKU." },
              variant_id: { type: "STRING", description: "Optional product variant UUID." },
              product_id: { type: "STRING", description: "Optional product UUID." },
              branch_id: { type: "STRING", description: "Optional branch UUID." },
              channel: { type: "STRING", description: "Optional customer channel." }
            },
            required: []
          }
        }
      }.freeze

      ALLOWED_TOOLS = TOOLS.keys.freeze

      class << self
        def names
          ALLOWED_TOOLS
        end

        alias tool_names names

        def allowed?(name)
          TOOLS.key?(name.to_s)
        end

        def fetch(name)
          entry = TOOLS[name.to_s]
          raise UnknownToolError, "Tool is not allowlisted: #{name.inspect}" if entry.nil?

          entry[:klass]
        end

        def definitions
          TOOLS.map do |name, entry|
            {
              "name" => name,
              "description" => entry[:description],
              "parameters" => entry[:parameters]
            }
          end
        end

        def call(name, arguments = nil, context: nil, **kwargs)
          tool = fetch(name)
          args = (arguments.is_a?(Hash) ? arguments.to_h : {}).transform_keys(&:to_sym)
          args.merge!(kwargs.transform_keys(&:to_sym))
          tool.call(context: context, **args)
        end
      end
    end
  end
end
