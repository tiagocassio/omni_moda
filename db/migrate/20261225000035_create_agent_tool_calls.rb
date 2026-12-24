class CreateAgentToolCalls < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_tool_calls, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :agent_run, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :tool_name, null: false
      t.jsonb :arguments_json, null: false, default: {}
      t.jsonb :result_json, null: false, default: {}
      t.integer :duration_milliseconds, null: false, default: 0
      t.string :status, null: false, default: "ok"
      t.timestamps
    end

    add_check_constraint :agent_tool_calls, "duration_milliseconds >= 0",
                         name: "agent_tool_calls_duration_milliseconds_non_negative"
    add_index :agent_tool_calls, [ :tenant_id, :branch_id, :status ]
    add_index :agent_tool_calls, [ :agent_run_id, :created_at ]
  end
end
