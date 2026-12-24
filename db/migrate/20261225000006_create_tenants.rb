class CreateTenants < ActiveRecord::Migration[8.1]
  def change
    create_table :tenants, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :whatsapp_driver, null: false, default: "wuzapi"
      t.text :instagram_access_token
      t.text :instagram_app_secret
      t.text :instagram_webhook_verify_token
      t.text :whatsapp_access_token
      t.text :whatsapp_webhook_secret
      t.string :whatsapp_phone
      t.string :instagram_handle
      t.text :bio
      t.string :ig_user_id
      t.string :wuzapi_base_url
      t.text :wuzapi_token
      t.text :webhook_verify_token
      t.string :whatsapp_phone_number_id
      t.string :whatsapp_business_account_id
      t.boolean :ai_agent_enabled, null: false, default: true
      t.boolean :ai_handoff_on_low_confidence, null: false, default: true
      t.text :ai_system_prompt_override
      t.timestamps
    end
    add_index :tenants, :slug, unique: true
    add_index :tenants, :whatsapp_phone_number_id, unique: true, where: "whatsapp_phone_number_id IS NOT NULL"
  end
end
