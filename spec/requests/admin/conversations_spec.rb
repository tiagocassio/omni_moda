# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin conversations", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Demo") }
  let!(:hq) { within_tenant(tenant) { tenant.headquarters_branch } }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:staff) { create(:user, email: "staff@example.com", password: "password123", name: "Staff") }
  let(:product) { create(:product, tenant: tenant, name: "Vestido Midi") }
  let!(:variant) { create(:product_variant, product: product, branch: hq, sku: "VEST-001") }

  before do
    host! "demo.example.com"
    clear_enqueued_jobs
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: staff, role: "staff", branches: [ hq ])
  end

  def sign_in(user)
    post session_path, params: { email: user.email, password: "password123" }
  end

  describe "GET /admin/conversations" do
    it "shows the split inbox with channel/status filters, badges and reply form" do
      conversation = create(:conversation, :instagram, tenant: tenant, branch: hq, contact_name: "Ana Souza",
                            product: product, product_variant: variant, ig_media_id: "media-42")
      create(:message, tenant: tenant, conversation: conversation, branch: hq, body: "Ainda tem o vestido?")
      sign_in(owner)

      get admin_conversations_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Conversas")
      expect(response.body).to include("Ana Souza")
      expect(response.body).to include("SKU VEST-001")
      expect(response.body).to include("Instagram media-42")
      expect(response.body).to include("Ainda tem o vestido?")
      expect(response.body).to include(reply_admin_conversation_path(conversation))
      expect(response.body).to include('name="message[body]"')
      expect(response.body).to include('name="channel"')
      expect(response.body).to include('name="status"')
      expect(response.body).to include("btn-sm")
    end

    it "filters conversations by channel, status and search term" do
      whatsapp = create(:conversation, tenant: tenant, branch: hq, contact_name: "Carlos WhatsApp",
                        status: "open")
      instagram = create(:conversation, :instagram, tenant: tenant, branch: hq, contact_name: "Beatriz Instagram",
                         status: "handoff_requested")
      sign_in(owner)

      get admin_conversations_path(channel: "instagram", status: "handoff_requested", q: "beatriz")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Beatriz Instagram")
      expect(response.body).not_to include("Carlos WhatsApp")
      expect(response.body).to include(admin_conversation_path(instagram))
      expect(whatsapp.id).to be_present
    end

    it "hides conversations from branches not assigned to a branch-scoped membership" do
      other_branch = create(:branch, tenant: tenant, name: "Filial Oeste", slug: "filial-oeste")
      create(:conversation, tenant: tenant, branch: other_branch, contact_name: "Cliente Outra Filial")
      create(:conversation, tenant: tenant, branch: hq, contact_name: "Cliente CRT")
      sign_in(staff)

      get admin_conversations_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Cliente CRT")
      expect(response.body).not_to include("Cliente Outra Filial")
    end

    it "shows the empty state when there are no conversations" do
      sign_in(owner)

      get admin_conversations_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Nenhuma conversa encontrada")
    end
  end

  describe "GET /admin/conversations/:id" do
    it "renders the selected conversation in the split inbox" do
      conversation = create(:conversation, tenant: tenant, branch: hq, contact_name: "Ana Selecionada")
      create(:message, tenant: tenant, conversation: conversation, branch: hq, body: "Mensagem no histórico")
      sign_in(owner)

      get admin_conversation_path(conversation)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ana Selecionada")
      expect(response.body).to include("Mensagem no histórico")
    end
  end

  describe "POST /admin/conversations/:id/reply" do
    it "sends the reply and redirects in HTML" do
      conversation = create(:conversation, tenant: tenant, branch: hq, contact_name: "Ana")
      sign_in(owner)

      post reply_admin_conversation_path(conversation), params: { message: { body: "Já estamos enviando!" } }

      expect(response).to redirect_to(admin_conversation_path(conversation))
      within_tenant(tenant, branch: hq) do
        message = conversation.messages.find_by!(direction: "outbound")
        expect(message.body).to eq("Já estamos enviando!")
        expect(message.status).to eq("sent")
      end
    end

    it "responds with Turbo Streams appending the message and replacing the form" do
      conversation = create(:conversation, tenant: tenant, branch: hq, contact_name: "Ana")
      sign_in(owner)

      post reply_admin_conversation_path(conversation),
           params: { message: { body: "Resposta via Turbo" } },
           headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include('target="conversation_messages"')
      expect(response.body).to include("Resposta via Turbo")
      expect(response.body).to include('target="reply_form"')
    end

    it "re-renders with validation errors when the body is blank" do
      conversation = create(:conversation, tenant: tenant, branch: hq, contact_name: "Ana")
      sign_in(owner)

      post reply_admin_conversation_path(conversation), params: { message: { body: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("não pode ficar em branco")
    end
  end
end
