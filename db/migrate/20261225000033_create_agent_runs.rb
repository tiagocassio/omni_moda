class CreateAgentRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_runs, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :conversation, type: :uuid, null: false, foreign_key: true
      t.references :inbound_message, type: :uuid, null: true, foreign_key: { to_table: :messages }
      t.string :status, null: false, default: "queued"
      t.string :model_name
      t.integer :prompt_tokens, null: false, default: 0
      t.integer :completion_tokens, null: false, default: 0
      t.integer :tool_calls_count, null: false, default: 0
      t.integer :latency_milliseconds, null: false, default: 0
      t.text :error_message
      t.text :response_text
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end

    add_check_constraint :agent_runs, "status IN ('queued', 'running', 'completed', 'handoff', 'failed')",
                         name: "agent_runs_status_valid"
    add_check_constraint :agent_runs, "prompt_tokens >= 0", name: "agent_runs_prompt_tokens_non_negative"
    add_check_constraint :agent_runs, "completion_tokens >= 0", name: "agent_runs_completion_tokens_non_negative"
    add_check_constraint :agent_runs, "tool_calls_count >= 0", name: "agent_runs_tool_calls_count_non_negative"
    add_check_constraint :agent_runs, "latency_milliseconds >= 0", name: "agent_runs_latency_milliseconds_non_negative"
    add_index :agent_runs, [ :tenant_id, :branch_id, :status ]
    add_index :agent_runs, [ :tenant_id, :conversation_id, :created_at ]
  end
end
