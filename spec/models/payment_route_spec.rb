# frozen_string_literal: true

require "rails_helper"

RSpec.describe PaymentRoute, type: :model do
  let!(:validapay) { create(:payment_integration, provider: "validapay", active: true) }
  let!(:asaas) { create(:payment_integration, provider: "asaas", active: true) }
  let!(:pagarme) { create(:payment_integration, provider: "pagarme", active: true) }
  let!(:stub) { create(:payment_integration, :stub, active: true) }

  it "accepts routes only for methods supported by the integration provider" do
    expect(build(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 1)).to be_valid
    expect(build(:payment_route, payment_integration: validapay, payment_method: "boleto", priority: 1)).not_to be_valid
    expect(build(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1)).to be_valid
    expect(build(:payment_route, payment_integration: asaas, payment_method: "boleto", priority: 1)).to be_valid
    expect(build(:payment_route, payment_integration: asaas, payment_method: "card", priority: 1)).not_to be_valid
    expect(build(:payment_route, payment_integration: pagarme, payment_method: "card", priority: 1)).to be_valid
    expect(build(:payment_route, payment_integration: stub, payment_method: "all", priority: 1)).to be_valid
  end

  it "validates payment method, positive priority and uniqueness of method per integration" do
    route = build(:payment_route, payment_integration: validapay, payment_method: "cash", priority: 1)
    expect(route).not_to be_valid

    zero = build(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 0)
    expect(zero).not_to be_valid

    create(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 1)
    duplicate = build(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 2)
    expect(duplicate).not_to be_valid
  end

  it "keeps enabled priorities unique per payment method" do
    create(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 1, enabled: true)
    conflict = build(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1, enabled: true)
    expect(conflict).not_to be_valid
    expect(conflict.errors[:priority]).to be_present

    disabled = build(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1, enabled: false)
    expect(disabled).to be_valid
    other_method = build(:payment_route, payment_integration: asaas, payment_method: "boleto", priority: 1, enabled: true)
    expect(other_method).to be_valid
  end

  it "orders specific method routes first and then all-method routes, skipping disabled routes and inactive integrations" do
    create(:payment_route, payment_integration: stub, payment_method: "all", priority: 1)
    create(:payment_route, payment_integration: stub, payment_method: "pix", priority: 1, enabled: false)
    create(:payment_route, payment_integration: validapay, payment_method: "pix", priority: 2)
    create(:payment_route, payment_integration: asaas, payment_method: "pix", priority: 1)
    pagarme.update!(active: false)
    create(:payment_route, payment_integration: pagarme, payment_method: "pix", priority: 3)

    result = described_class.ordered_for("pix").map { |route| route.payment_integration.provider }

    expect(result).to eq(%w[asaas validapay stub])
  end
end
