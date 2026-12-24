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
      conversation = create(:conversation, :instagram, tenant: tenant, branch: hq, customer_name: "Ana Souza",
                            external_user_id: "ig-ana", product: product, product_variant: variant,
                            instagram_media_id: "media-42")
      create(:message, tenant: tenant, conversation: conversation, branch: hq, content: "Ainda tem o vestido?")
      sign_in(owner)

      get admin_conversations_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Conversas")
      expect(response.body).to include("Ana Souza")
      expect(response.body).to include("SKU VEST-001")
      expect(response.body).to include("Instagram media-42")
      expect(response.body).to include("Ainda tem o vestido?")
      expect(response.body).to include(reply_admin_conversation_path(conversation))
      expect(response.body).to include('name="message[content]"')
      expect(response.body).to include('name="channel"')
      expect(response.body).to include('name="status"')
      expect(response.body).to include("btn-sm")
      expect(response.body).to include('data-lucide="camera"')
      expect(response.body).to include(toggle_handoff_admin_conversation_path(conversation))
      expect(response.body).to include("Atendimento automático ativo")
    end

    it "shows the AI-authored badge on outbound messages created by the agent" do
      conversation = create(:conversation, tenant: tenant, branch: hq, customer_name: "Ana IA",
                            external_user_id: "ig-ai-badge")
      create(:message, :outbound, tenant: tenant, conversation: conversation, branch: hq,
             content: "Resposta gerada", metadata: { "authored_by" => "ai" })
      sign_in(owner)

      get admin_conversation_path(conversation)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Resposta automática")
      expect(response.body).to include("Resposta gerada")
    end

    it "filters conversations by channel, status and search term" do
      whatsapp = create(:conversation, tenant: tenant, branch: hq, customer_name: "Carlos WhatsApp",
                        external_user_id: "5511999990000", status: "open")
      instagram = create(:conversation, :instagram, tenant: tenant, branch: hq, customer_name: "Beatriz Instagram",
                         external_user_id: "ig-beatriz", status: "handoff")
      sign_in(owner)

      get admin_conversations_path(channel: "instagram", status: "handoff", q: "beatriz")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Beatriz Instagram")
      expect(response.body).not_to include("Carlos WhatsApp")
      expect(response.body).to include(admin_conversation_path(instagram))
      expect(whatsapp.id).to be_present
    end

    it "hides conversations from branches not assigned to a branch-scoped membership" do
      other_branch = create(:branch, tenant: tenant, name: "Filial Oeste", slug: "filial-oeste")
      create(:conversation, tenant: tenant, branch: other_branch, customer_name: "Cliente Outra Filial",
             external_user_id: "user-other")
      create(:conversation, tenant: tenant, branch: hq, customer_name: "Cliente CRT",
             external_user_id: "user-crt")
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
      conversation = create(:conversation, tenant: tenant, branch: hq, customer_name: "Ana Selecionada",
                            external_user_id: "user-selected")
      create(:message, tenant: tenant, conversation: conversation, branch: hq, content: "Mensagem no histórico")
      sign_in(owner)

      get admin_conversation_path(conversation)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ana Selecionada")
      expect(response.body).to include("Mensagem no histórico")
    end
  end

  describe "POST /admin/conversations/:id/reply" do
    it "sends the reply and redirects in HTML" do
      conversation = create(:conversation, tenant: tenant, branch: hq, customer_name: "Ana",
                            external_user_id: "user-reply")
      sign_in(owner)

      post reply_admin_conversation_path(conversation), params: { message: { content: "Já estamos enviando!" } }

      expect(response).to redirect_to(admin_conversation_path(conversation))
      within_tenant(tenant, branch: hq) do
        message = conversation.messages.find_by!(direction: "outbound")
        expect(message.content).to eq("Já estamos enviando!")
        expect(message.status).to eq("sent")
      end
    end

    it "responds with Turbo Streams appending the message and replacing the form" do
      conversation = create(:conversation, tenant: tenant, branch: hq, customer_name: "Ana",
                            external_user_id: "user-turbo")
      sign_in(owner)

      post reply_admin_conversation_path(conversation),
           params: { message: { content: "Resposta via Turbo" } },
           headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include('target="conversation_messages"')
      expect(response.body).to include("Resposta via Turbo")
      expect(response.body).to include('target="reply_form"')
    end

    it "re-renders with validation errors when the content is blank" do
      conversation = create(:conversation, tenant: tenant, branch: hq, customer_name: "Ana",
                            external_user_id: "user-blank")
      sign_in(owner)

      post reply_admin_conversation_path(conversation), params: { message: { content: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("não pode ficar em branco")
    end
  end

  describe "PATCH /admin/conversations/:id/toggle_handoff" do
    it "toggles between human handoff and open through the command bus" do
      conversation = create(:conversation, tenant: tenant, branch: hq, status: "open",
                            customer_name: "Ana Toggle", external_user_id: "user-toggle")
      sign_in(owner)

      patch toggle_handoff_admin_conversation_path(conversation)

      expect(response).to redirect_to(admin_conversation_path(conversation))
      within_tenant(tenant, branch: hq) do
        expect(conversation.reload.status).to eq("handoff")
        expect(DomainEvent.where(event_type: "conversation.handoff_requested").count).to eq(1)
      end

      patch toggle_handoff_admin_conversation_path(conversation)

      expect(response).to redirect_to(admin_conversation_path(conversation))
      within_tenant(tenant, branch: hq) { expect(conversation.reload.status).to eq("open") }
    end
  end
end
