class AddAiSettingsToTenants < ActiveRecord::Migration[8.1]
  def change
    add_column :tenants, :ai_agent_enabled, :boolean, null: false, default: true
    add_column :tenants, :ai_handoff_on_low_confidence, :boolean, null: false, default: true
    add_column :tenants, :ai_system_prompt_override, :text
  end
end
