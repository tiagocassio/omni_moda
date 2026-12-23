require "rails_helper"

RSpec.describe Tenants::Resolver do
  let!(:tenant) { create(:tenant, slug: "demo") }

  def resolve(host)
    request = ActionDispatch::TestRequest.create("HTTP_HOST" => host)
    described_class.call(request)
  end

  it "resolves the tenant from the subdomain" do
    expect(resolve("demo.example.com")).to eq(tenant)
  end

  it "returns nil on the bare domain" do
    expect(resolve("example.com")).to be_nil
  end

  it "ignores reserved subdomains" do
    expect(resolve("www.example.com")).to be_nil
    expect(resolve("app.example.com")).to be_nil
  end

  it "returns nil for an unknown subdomain" do
    expect(resolve("unknown.example.com")).to be_nil
  end
end
