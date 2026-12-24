# frozen_string_literal: true

class AgentRun < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  STATUSES = %w[queued running completed handoff failed].freeze

  # ActiveRecord reserves an instance method named model_name for naming;
  # allow the llm provider model column to use that attribute name.
  def self.instance_method_already_implemented?(name)
    return false if name.to_s == "model_name"

    super
  end

  belongs_to :branch
  belongs_to :conversation
  belongs_to :inbound_message, class_name: "Message", optional: true
  has_many :tool_calls, class_name: "AgentToolCall", dependent: :destroy, inverse_of: :agent_run

  enum :status, {
    queued: "queued",
    running: "running",
    completed: "completed",
    handoff: "handoff",
    failed: "failed"
  }, default: "queued", validate: true

  normalizes :model_name, :error_message, with: ->(value) { value.to_s.strip.presence }
  normalizes :response_text, with: ->(value) { value.to_s.strip.presence }

  validates :prompt_tokens, :completion_tokens, :tool_calls_count, :latency_milliseconds,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :conversation_belongs_to_tenant_and_branch
  validate :inbound_message_belongs_to_conversation

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  # The llm model column shares its name with ActiveModel::Naming#model_name.
  # Delegate naming helpers on the returned String so validation messages and
  # policy lookups keep working while callers still receive the stored model.
  class ModelNameValue < String
    def initialize(value, model_class)
      super(value.to_s)
      @model_class = model_class
    end

    def human
      @model_class.model_name.human
    end

    def i18n_key
      @model_class.model_name.i18n_key
    end

    def param_key
      @model_class.model_name.param_key
    end

    def route_key
      @model_class.model_name.route_key
    end

    def singular_route_key
      @model_class.model_name.singular_route_key
    end

    def name
      @model_class.model_name.name
    end
  end

  def model_name
    ModelNameValue.new(self[:model_name], self.class)
  end

  # Pundit infers policy names from model_name; the llm model column shadows it.
  def policy_class
    AgentRunPolicy
  end

  def total_tokens
    prompt_tokens + completion_tokens
  end

  private

  def conversation_belongs_to_tenant_and_branch
    return if conversation.nil? || tenant_id.nil? || branch_id.nil?
    return if conversation.tenant_id == tenant_id && conversation.branch_id == branch_id

    errors.add(:conversation, :tenant_mismatch)
  end

  def inbound_message_belongs_to_conversation
    return if inbound_message.nil? || conversation.nil?
    return if inbound_message.conversation_id == conversation.id

    errors.add(:inbound_message, :conversation_mismatch)
  end
end
