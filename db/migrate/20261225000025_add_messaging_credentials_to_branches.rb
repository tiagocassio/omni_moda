class AddMessagingCredentialsToBranches < ActiveRecord::Migration[8.1]
  def change
    change_table :branches, bulk: true do |t|
      t.string :wuzapi_base_url
      t.text :wuzapi_token
      t.text :webhook_verify_token
      t.string :ig_user_id
      t.string :whatsapp_phone_number_id
      t.text :whatsapp_access_token
      t.text :whatsapp_webhook_secret
      t.text :instagram_access_token
      t.text :instagram_app_secret
      t.text :instagram_webhook_verify_token
    end
    add_index :branches, [ :tenant_id, :ig_user_id ], unique: true, where: "ig_user_id IS NOT NULL"
    add_index :branches, [ :tenant_id, :whatsapp_phone_number_id ], unique: true,
              where: "whatsapp_phone_number_id IS NOT NULL"
  end
end
