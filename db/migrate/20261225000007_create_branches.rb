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
      t.timestamps
    end
    add_index :branches, [ :tenant_id, :slug ], unique: true
    add_index :branches, [ :tenant_id, :code ], unique: true, where: "code IS NOT NULL"
    add_index :branches, [ :tenant_id, :is_headquarters ],
              unique: true, where: "is_headquarters = TRUE",
              name: "index_branches_on_tenant_single_headquarters"
    add_index :branches, [ :tenant_id, :active ]
  end
end
