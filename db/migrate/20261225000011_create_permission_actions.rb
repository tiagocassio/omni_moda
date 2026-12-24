class CreatePermissionActions < ActiveRecord::Migration[8.1]
  def change
    create_table :permission_actions, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :permission, type: :uuid, null: false, foreign_key: true
      t.string :action, null: false
      t.timestamps
    end
    add_index :permission_actions, [ :permission_id, :action ], unique: true
  end
end
