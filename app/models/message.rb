class Message < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  DIRECTIONS = %w[inbound outbound].freeze
  STATUSES = %w[received queued sent failed].freeze

  belongs_to :branch
  belongs_to :conversation
  has_many :agent_runs, class_name: "AgentRun", foreign_key: :inbound_message_id, dependent: :nullify,
                        inverse_of: :inbound_message

  enum :direction, { inbound: "inbound", outbound: "outbound" }, validate: true
  enum :status, {
    received: "received",
    queued: "queued",
    sent: "sent",
    failed: "failed"
  }, default: "received", validate: true

  normalizes :content, with: ->(content) { content.to_s.strip }
  normalizes :media_url, :external_message_id, :sender_name, :error_message,
             with: ->(value) { value.to_s.strip.presence }

  before_validation :inherit_conversation_scope, on: :create, prepend: true

  validates :content, presence: true, unless: -> { media_url.present? }
  validates :external_message_id, uniqueness: { scope: :tenant_id }, allow_nil: true
  validate :conversation_matches_tenant_and_branch

  scope :chronological, -> { order(:created_at, :id) }

  def ai_authored?
    metadata.to_h.slice("authored_by", "source").value?("ai") || ActiveModel::Type::Boolean.new.cast(metadata.to_h["ai_generated"])
  end

  private

  def inherit_conversation_scope
    return if conversation.nil?

    self.branch ||= conversation.branch
    self.tenant ||= conversation.tenant
  end

  def conversation_matches_tenant_and_branch
    return if conversation.nil?

    if tenant_id.present? && conversation.tenant_id != tenant_id
      errors.add(:conversation, :tenant_mismatch)
    end
    return if branch_id.blank? || conversation.branch_id == branch_id

    errors.add(:conversation, :branch_mismatch)
  end
end
