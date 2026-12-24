# frozen_string_literal: true

module Admin
  class AgentRunsController < BaseController
    before_action :set_agent_run, only: %i[show]

    def index
      authorize AgentRun
      @result = QueryBus.ask(
        Ai::Queries::AgentRunAudit,
        scope: Current.tenant.agent_runs,
        tenant: Current.tenant,
        params: params
      )
      @agent_runs = @result.runs
      @counts = @result.counts
    end

    def show
      authorize @agent_run
    end

    private

    def set_agent_run
      @agent_run = Current.tenant.agent_runs.includes(:conversation, :branch, :tool_calls).find(params[:id])
    end
  end
end
