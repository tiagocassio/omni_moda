class CreateRolePermissions < ActiveRecord::Migration[8.1]
  def change
    create_table :role_permissions, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :role, type: :uuid, null: false, foreign_key: true
      t.references :permission_action, type: :uuid, null: false, foreign_key: true
      t.timestamps
    end
    add_index :role_permissions, [ :role_id, :permission_action_id ], unique: true,
              name: "index_role_permissions_on_role_and_action"
  end
end
