# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin agent runs", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Demo") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:staff) { create(:user, email: "staff@example.com", password: "password123", name: "Staff") }
  let(:conversation) do
    create(:conversation, tenant: tenant, branch: hq, customer_name: "Ana Auditoria", external_user_id: "5511999990000")
  end

  before do
    host! "demo.example.com"
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: staff, role: "staff", branches: [ hq ])
  end

  def sign_in(user)
    post session_path, params: { email: user.email, password: "password123" }
  end

  describe "GET /admin/agent_runs" do
    it "lists runs with status, latency, tokens and expandable tool calls" do
      run = create(:agent_run, tenant: tenant, branch: hq, conversation: conversation, status: "completed",
                   latency_milliseconds: 320, prompt_tokens: 15, completion_tokens: 25, tool_calls_count: 1)
      create(:agent_tool_call, agent_run: run, tenant: tenant, branch: hq, tool_name: "lookup_product_by_sku",
             arguments_json: { "sku" => "VEST-001" }, result_json: { "available_stock" => 3, "sku" => "VEST-001" },
             duration_milliseconds: 42, status: "ok")
      sign_in(owner)

      get admin_agent_runs_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Histórico de respostas")
      expect(response.body).to include("Ana Auditoria")
      expect(response.body).to include("Respondida")
      expect(response.body).to include("320 ms")
      expect(response.body).to include("15 + 25")
      expect(response.body).to include("lookup_product_by_sku")
      expect(response.body).to include("SKU VEST-001")
      expect(response.body).to include("42 ms")
      expect(response.body).to include("available_stock")
      expect(response.body).to include("<details")
      expect(response.body).to include(admin_agent_run_path(run))
      expect(response.body).to include("btn-sm")
    end

    it "filters by status and search term" do
      create(:agent_run, :failed, tenant: tenant, branch: hq, conversation: conversation, error_message: "timeout")
      create(:agent_run, tenant: tenant, branch: hq, conversation: conversation, status: "completed",
             response_text: "Resposta que deve sumir no filtro")
      sign_in(owner)

      get admin_agent_runs_path(status: "failed", q: "timeout")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Falhou")
      expect(response.body).to include("timeout")
      expect(response.body).not_to include("Resposta que deve sumir no filtro")
    end

    it "hides runs from another branch" do
      other_branch = create(:branch, tenant: tenant, name: "Filial Oculta", slug: "filial-oculta")
      other_conversation = create(:conversation, tenant: tenant, branch: other_branch, external_user_id: "user-other",
                                  customer_name: "Cliente Outra Filial")
      create(:agent_run, tenant: tenant, branch: other_branch, conversation: other_conversation)
      create(:agent_run, tenant: tenant, branch: hq, conversation: conversation)
      sign_in(staff)

      get admin_agent_runs_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ana Auditoria")
      expect(response.body).not_to include("Cliente Outra Filial")
    end

    it "shows the empty state" do
      sign_in(owner)

      get admin_agent_runs_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Nenhuma resposta encontrada")
    end
  end

  describe "GET /admin/agent_runs/:id" do
    it "shows the audit detail with response, error and tool call payloads" do
      run = create(:agent_run, :failed, tenant: tenant, branch: hq, conversation: conversation,
                   error_message: "Falha no provedor", response_text: nil, latency_milliseconds: 120)
      create(:agent_tool_call, agent_run: run, tenant: tenant, branch: hq, tool_name: "check_branch_stock",
             arguments_json: { "product_id" => "abc" }, result_json: { "total_available" => 4 }, duration_milliseconds: 18)
      sign_in(owner)

      get admin_agent_run_path(run)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ana Auditoria")
      expect(response.body).to include("Falha no provedor")
      expect(response.body).to include("check_branch_stock")
      expect(response.body).to include("total_available")
      expect(response.body).to include("Ferramentas consultadas")
      expect(response.body).to include(admin_conversation_path(conversation))
      expect(response.body).to include("120 ms")
      expect(response.body).to include("btn-sm")
    end
  end
end
