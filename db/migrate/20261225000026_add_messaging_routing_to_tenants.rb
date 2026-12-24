class AddMessagingRoutingToTenants < ActiveRecord::Migration[8.1]
  def change
    change_table :tenants, bulk: true do |t|
      t.string :wuzapi_base_url
      t.text :wuzapi_token
      t.text :webhook_verify_token
      t.string :whatsapp_phone_number_id
      t.string :whatsapp_business_account_id
    end
    add_index :tenants, :whatsapp_phone_number_id, unique: true, where: "whatsapp_phone_number_id IS NOT NULL"
  end
end
