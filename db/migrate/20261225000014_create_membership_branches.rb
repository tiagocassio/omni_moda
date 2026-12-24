class CreateMembershipBranches < ActiveRecord::Migration[8.1]
  def change
    create_table :membership_branches, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :membership, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.timestamps
    end
    add_index :membership_branches, [ :membership_id, :branch_id ], unique: true
    add_index :membership_branches, [ :tenant_id, :branch_id ]
  end
end
