# frozen_string_literal: true

class AgentToolCall < ApplicationRecord
  include TenantScoped
  include BranchAssignable

  SUCCESS_STATUSES = %w[ok success completed].freeze

  belongs_to :branch
  belongs_to :agent_run

  normalizes :tool_name, with: ->(value) { value.to_s.strip }
  normalizes :status, with: ->(value) { value.to_s.strip.presence || "ok" }

  before_validation :inherit_agent_run_scope, on: :create, prepend: true

  validates :tool_name, presence: true
  validates :duration_milliseconds, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :agent_run_belongs_to_tenant_and_branch

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def success?
    SUCCESS_STATUSES.include?(status.to_s)
  end

  def failed?
    !success?
  end

  private

  def inherit_agent_run_scope
    return if agent_run.nil?

    self.branch ||= agent_run.branch
    self.tenant ||= agent_run.tenant
  end

  def agent_run_belongs_to_tenant_and_branch
    return if agent_run.nil? || tenant_id.nil? || branch_id.nil?
    return if agent_run.tenant_id == tenant_id && agent_run.branch_id == branch_id

    errors.add(:agent_run, :tenant_mismatch)
  end
end
