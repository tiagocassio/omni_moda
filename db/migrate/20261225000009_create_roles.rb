class CreateRoles < ActiveRecord::Migration[8.1]
  def change
    create_table :roles, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: true, foreign_key: true
      t.string :name, null: false
      t.string :key, null: false
      t.string :description
      t.string :scope_type, null: false, default: "tenant"
      t.timestamps
    end
    add_check_constraint :roles, "scope_type IN ('tenant', 'branch')", name: "roles_scope_type_valid"
    add_index :roles, :key, unique: true, where: "tenant_id IS NULL", name: "index_roles_on_global_key"
    add_index :roles, [ :tenant_id, :key ], unique: true, where: "tenant_id IS NOT NULL"
  end
end
