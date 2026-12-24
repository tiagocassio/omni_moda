# frozen_string_literal: true

module Admin
  class ConversationsController < BaseController
    before_action :set_conversation, only: %i[show reply toggle_handoff]

    def index
      authorize Conversation
      load_inbox
    end

    def show
      authorize @conversation
      @selected_conversation = @conversation
      load_inbox
      render :index
    end

    def reply
      authorize @conversation, :reply?

      result = CommandBus.dispatch(
        Messaging::Commands::SendOutboundMessage,
        conversation: @conversation,
        content: params.dig(:message, :content) || params.dig(:message, :body),
        sender_name: current_user&.name
      )

      if result.success
        respond_to do |format|
          format.turbo_stream { render_reply_stream(result.conversation, result.message) }
          format.html { redirect_to admin_conversation_path(@conversation), notice: t("admin.conversations.flash.replied") }
        end
      else
        @selected_conversation = @conversation
        load_inbox
        @message = result.message
        respond_to do |format|
          format.turbo_stream do
            render turbo_stream: turbo_stream.replace(
              "reply_form",
              partial: "admin/conversations/reply_form",
              locals: { conversation: @conversation, message: @message }
            ), status: :unprocessable_content
          end
          format.html do
            flash.now[:alert] = result.error.presence || @message.errors.full_messages.to_sentence
            render :index, status: :unprocessable_content
          end
        end
      end
    end

    def toggle_handoff
      authorize @conversation, :manage?

      CommandBus.dispatch(
        Messaging::Commands::UpdateHandoff,
        conversation: @conversation,
        handoff: !@conversation.handoff?,
        reason: t("admin.conversations.flash.handoff_reason")
      )
      redirect_to admin_conversation_path(@conversation), notice: t("admin.conversations.flash.handoff_updated")
    end

    private

    def set_conversation
      @conversation = Current.tenant.conversations.includes(:branch, :product, :product_variant).find(params[:id])
    end

    def load_inbox
      result = QueryBus.ask(
        Messaging::Queries::InboxConversations,
        scope: Current.tenant.conversations,
        tenant: Current.tenant,
        params: params
      )
      @conversations = result.conversations
      @conversation_counts = result.counts
      @selected_conversation ||= @conversations.first
      @messages = @selected_conversation ? @selected_conversation.messages.chronological.to_a : []
      @message ||= Message.new
    end

    def render_reply_stream(conversation, message)
      render turbo_stream: [
        turbo_stream.append(
          "conversation_messages",
          partial: "admin/conversations/message",
          locals: { message: message }
        ),
        turbo_stream.replace(
          "reply_form",
          partial: "admin/conversations/reply_form",
          locals: { conversation: conversation, message: Message.new }
        ),
        turbo_stream.replace(
          "conversation_item_#{conversation.id}",
          partial: "admin/conversations/conversation_item",
          locals: { conversation: conversation }
        )
      ]
    end
  end
end
