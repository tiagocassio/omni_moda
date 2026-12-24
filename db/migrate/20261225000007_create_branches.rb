class CreateBranches < ActiveRecord::Migration[8.1]
  def change
    create_table :branches, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.string :code
      t.boolean :is_headquarters, null: false, default: false
      t.string :whatsapp_phone
      t.string :instagram_handle
      t.boolean :active, null: false, default: true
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
      t.text :payment_settings
      t.timestamps
    end
    add_index :branches, [ :tenant_id, :slug ], unique: true
    add_index :branches, [ :tenant_id, :code ], unique: true, where: "code IS NOT NULL"
    add_index :branches, [ :tenant_id, :is_headquarters ],
              unique: true, where: "is_headquarters = TRUE",
              name: "index_branches_on_tenant_single_headquarters"
    add_index :branches, [ :tenant_id, :active ]
    add_index :branches, [ :tenant_id, :ig_user_id ], unique: true, where: "ig_user_id IS NOT NULL"
    add_index :branches, [ :tenant_id, :whatsapp_phone_number_id ], unique: true,
                                                                   where: "whatsapp_phone_number_id IS NOT NULL"
  end
end
