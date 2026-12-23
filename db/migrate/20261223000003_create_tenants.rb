class CreateTenants < ActiveRecord::Migration[8.1]
  def change
    create_table :tenants do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :whatsapp_driver, null: false, default: "wuzapi"

      # Provider credentials are encrypted at rest by Active Record Encryption
      # (see the encrypts declarations in Tenant).
      t.text :instagram_access_token
      t.text :instagram_app_secret
      t.text :instagram_webhook_verify_token
      t.text :whatsapp_access_token
      t.text :whatsapp_webhook_secret
      t.text :payment_api_key
      t.text :payment_webhook_secret

      t.timestamps
    end

    add_index :tenants, :slug, unique: true
  end
end
