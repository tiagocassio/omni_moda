require "rails_helper"

RSpec.describe TenantScopeMiddleware do
  let!(:tenant) { create(:tenant, slug: "demo") }

  it "opens the tenant context from the store subdomain for the request" do
    captured = {}
    app = lambda do |_env|
      captured[:tenant_id] = OmniModa::TenantContext.current_tenant_id
      captured[:setting] = ActiveRecord::Base.connection.select_value(
        "SELECT current_setting('app.current_tenant_id', true)"
      )
      [ 200, {}, [ "ok" ] ]
    end

    request = ActionDispatch::TestRequest.create("HTTP_HOST" => "demo.example.com")
    status, = described_class.new(app).call(request.env)

    expect(status).to eq(200)
    expect(captured[:tenant_id]).to eq(tenant.id)
    expect(captured[:setting].to_s).to eq(tenant.id.to_s)
    expect(OmniModa::TenantContext.current_tenant_id).to be_nil
  end

  it "runs without a tenant context on the bare domain" do
    captured = {}
    app = lambda do |_env|
      captured[:tenant_id] = OmniModa::TenantContext.current_tenant_id
      [ 200, {}, [ "ok" ] ]
    end

    request = ActionDispatch::TestRequest.create("HTTP_HOST" => "example.com")
    described_class.new(app).call(request.env)

    expect(captured[:tenant_id]).to be_nil
  end
end
