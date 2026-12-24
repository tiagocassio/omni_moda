class Message < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  DIRECTIONS = %w[inbound outbound].freeze
  STATUSES = %w[received queued sent failed].freeze

  belongs_to :branch
  belongs_to :conversation

  enum :direction, { inbound: "inbound", outbound: "outbound" }, validate: true
  enum :status, {
    received: "received",
    queued: "queued",
    sent: "sent",
    failed: "failed"
  }, default: "received", validate: true

  normalizes :body, with: ->(body) { body.to_s.strip }
  normalizes :external_message_id, :sender_name, :error_message,
             with: ->(value) { value.to_s.strip.presence }

  before_validation :inherit_conversation_scope, on: :create, prepend: true

  validates :body, presence: true
  validates :external_message_id, uniqueness: { scope: %i[tenant_id branch_id] }, allow_nil: true
  validate :conversation_matches_tenant_and_branch

  scope :chronological, -> { order(:created_at, :id) }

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
