# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Ai::Tools" do
  let(:tenant) { create(:tenant, slug: "tool-store", name: "Loja Ferramentas", whatsapp_phone: "5511999990000",
                         instagram_handle: "loja_tools") }
  let(:branch) { within_tenant(tenant) { tenant.headquarters_branch } }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos", tags: %w[verao]) }
  let!(:variant) do
    create(:product_variant, product: product, branch: branch, sku: "VEST-001", color: "Preto", size: "M",
           price_cents: 12990, stock_total: 4, stock_reserved: 1)
  end

  def context(conversation: nil)
    { tenant: tenant, branch: branch, conversation: conversation }
  end

  describe Ai::Tools::Registry do
    it "exposes only the deterministic allowlisted tools" do
      expect(described_class.names).to contain_exactly(
        "lookup_product_by_sku", "search_catalog", "check_branch_stock",
        "get_storefront_links", "request_human_handoff",
        "reserve_stock", "check_reservation_status", "create_pix_checkout",
        "request_virtual_try_on"
      )
      expect(described_class.allowed?("lookup_product_by_sku")).to be(true)
      expect(described_class.allowed?("run_sql")).to be(false)
      expect(described_class.definitions.map { |tool| tool["name"] }).to match_array(described_class.names)
    end

    it "raises for unknown tools" do
      expect { described_class.fetch("run_sql") }.to raise_error(Ai::Tools::UnknownToolError)
      expect { described_class.call("drop_table", context: context) }.to raise_error(Ai::Tools::UnknownToolError)
    end
  end

  describe Ai::Tools::ReserveStock do
    it "reserves stock through the inventory command and never mutates stock directly" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, sku: "VEST-001", quantity: 2)
      end

      expect(result[:success]).to be(true)
      expect(result[:found]).to be(true)
      expect(result[:sku]).to eq("VEST-001")
      expect(result[:quantity]).to eq(2)
      expect(result[:available_stock]).to eq(1)
      expect(result[:expires_at]).to be_present
      within_tenant(tenant, branch: branch) do
        expect(variant.reload.stock_reserved).to eq(3)
        expect(StockReservation.find(result[:reservation_id]).status).to eq("active")
        expect(DomainEvent.where(event_type: "reservation.created").count).to eq(1)
      end
    end

    it "returns a failure payload without overselling" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, sku: "VEST-001", quantity: 10)
      end

      expect(result[:success]).to be(false)
      expect(result[:error]).to include("insufficient stock")
      within_tenant(tenant, branch: branch) do
        expect(variant.reload.stock_reserved).to eq(1)
      end
    end

    it "checks reservation status and creates a Pix checkout" do
      reservation = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, sku: "VEST-001", quantity: 1)
      end
      status = within_tenant(tenant, branch: branch) do
        Ai::Tools::Registry.call("check_reservation_status", context: context, reservation_id: reservation[:reservation_id])
      end
      expect(status[:found]).to be(true)
      expect(status[:status]).to eq("active")

      checkout = within_tenant(tenant, branch: branch) do
        Ai::Tools::Registry.call("create_pix_checkout", context: context, sku: "VEST-001", quantity: 1)
      end
      expect(checkout[:success]).to be(true)
      expect(checkout[:order_id]).to be_present
      expect(checkout[:qr_code_payload]).to include("BR.GOV.BCB.PIX")
      expect(checkout[:reservation_id]).to be_present
    end
  end

  describe Ai::Tools::RequestVirtualTryOn do
    let(:conversation) do
      create(:conversation, tenant: tenant, branch: branch, channel: "whatsapp", external_user_id: "5511999990001")
    end

    it "asks for explicit opt-in through the command bus and creates no job without consent" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context(conversation: conversation), sku: "VEST-001")
      end

      expect(result[:success]).to be(false)
      expect(result[:found]).to be(true)
      expect(result[:consent_required]).to be(true)
      expect(result[:message]).to include("consentimento")
      within_tenant(tenant, branch: branch) do
        expect(TryOnJob.count).to eq(0)
        expect(conversation.messages.outbound.where("metadata ? 'try_on_consent_request'")).to exist
        expect(DomainEvent.where(event_type: "try_on.requested").count).to eq(0)
      end
    end

    it "creates the job only after an active consent exists" do
      create(:try_on_consent, tenant: tenant, branch: branch, channel: "whatsapp",
                              external_user_id: conversation.external_user_id, conversation: conversation)

      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context(conversation: conversation), sku: "VEST-001")
      end

      expect(result[:success]).to be(true)
      expect(result[:consent_required]).to be(false)
      expect(result[:try_on_job_id]).to be_present
      expect(result[:status]).to eq("queued")
      expect(result[:sku]).to eq("VEST-001")
      within_tenant(tenant, branch: branch) do
        job = TryOnJob.find(result[:try_on_job_id])
        expect(job.status).to eq("queued")
        expect(job.try_on_consent.external_user_id).to eq(conversation.external_user_id)
        expect(DomainEvent.where(event_type: "try_on.requested").count).to eq(1)
      end
      expect(TryOn::ProcessJob).to have_been_enqueued
    end
  end

  describe Ai::Tools::LookupProductBySku do
    it "returns deterministic price and available stock from the database" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, sku: "vest-001")
      end

      expect(result[:found]).to be(true)
      expect(result[:product_id]).to eq(product.id)
      expect(result[:product_name]).to eq("Vestido Midi")
      expect(result[:sku]).to eq("VEST-001")
      expect(result[:price_cents]).to eq(12990)
      expect(result[:price_brl]).to eq("R$ 129,90")
      expect(result[:stock_total]).to eq(4)
      expect(result[:stock_reserved]).to eq(1)
      expect(result[:available_stock]).to eq(3)
      expect(result[:in_stock]).to be(true)
      expect(result[:variants].first[:available_stock]).to eq(3)
    end

    it "returns found false for missing or inactive products" do
      within_tenant(tenant, branch: branch) { product.update!(active: false) }
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, sku: "VEST-001")
      end

      expect(result[:found]).to be(false)
      expect(result[:variants]).to be_empty
    end

    it "does not see SKUs from another tenant" do
      other_tenant = create(:tenant, slug: "other-tools")
      other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
      other_product = create(:product, tenant: other_tenant, name: "Vestido Alheio")
      create(:product_variant, product: other_product, branch: other_branch, sku: "OTHER-SKU")

      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, sku: "OTHER-SKU")
      end

      expect(result[:found]).to be(false)
    end
  end

  describe Ai::Tools::SearchCatalog do
    it "delegates to the hybrid retriever and returns serialized products" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, query: "vestido", limit: 3)
      end

      expect(result[:count]).to be >= 1
      expect(result[:products].first[:id]).to eq(product.id)
      expect(result[:products].first[:variants].first[:sku]).to eq("VEST-001")
      expect(result[:products].first[:variants].first[:available_stock]).to eq(3)
    end
  end

  describe Ai::Tools::CheckBranchStock do
    it "returns real-time available stock per size and color" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, product_id: product.id)
      end

      expect(result[:found]).to be(true)
      expect(result[:total_available]).to eq(3)
      stock = result[:variants].first
      expect(stock[:size]).to eq("M")
      expect(stock[:color]).to eq("Preto")
      expect(stock[:sku]).to eq("VEST-001")
      expect(stock[:available_stock]).to eq(3)
      expect(stock[:branch_name]).to eq(branch.name)
    end

    it "returns no stock for another tenant product or malformed ids" do
      other_tenant = create(:tenant, slug: "other-stock")
      other_branch = within_tenant(other_tenant) { other_tenant.headquarters_branch }
      other_product = create(:product, tenant: other_tenant, name: "Produto Alheio")
      create(:product_variant, product: other_product, branch: other_branch)

      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, product_id: other_product.id)
      end
      expect(result[:found]).to be(false)

      malformed = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, product_id: "not-a-uuid")
      end
      expect(malformed[:found]).to be(false)
    end
  end

  describe Ai::Tools::GetStorefrontLinks do
    it "returns storefront, WhatsApp and Instagram Direct links" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, product_id: product.id)
      end

      expect(result[:found]).to be(true)
      expect(result[:storefront_path]).to eq("/s/tool-store")
      expect(result[:storefront_url]).to include("/s/tool-store")
      expect(result[:whatsapp_url]).to start_with("https://wa.me/5511999990000?text=")
      expect(CGI.unescape(result[:whatsapp_url])).to include("Vestido Midi", "VEST-001")
      expect(result[:instagram_direct_url]).to eq("https://ig.me/m/loja_tools")
      expect(result[:instagram_handle]).to eq("loja_tools")
    end

    it "returns found false for an unknown product" do
      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context, product_id: SecureRandom.uuid)
      end

      expect(result[:found]).to be(false)
    end
  end

  describe Ai::Tools::RequestHumanHandoff do
    it "hands the conversation off through the command bus and records the domain event" do
      conversation = create(:conversation, tenant: tenant, branch: branch, status: "open")

      result = within_tenant(tenant, branch: branch) do
        described_class.call(context: context(conversation: conversation), reason: "Cliente pediu atendente")
      end

      expect(result[:success]).to be(true)
      expect(result[:status]).to eq("handoff")
      within_tenant(tenant, branch: branch) do
        expect(conversation.reload.status).to eq("handoff")
        event = DomainEvent.find_by(event_type: "conversation.handoff_requested")
        expect(event).to be_present
        expect(event.branch_id).to eq(branch.id)
      end
    end
  end
end
