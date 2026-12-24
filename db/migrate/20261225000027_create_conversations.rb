class CreateConversations < ActiveRecord::Migration[8.1]
  def change
    create_table :conversations, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :product, type: :uuid, null: true, foreign_key: true
      t.references :product_variant, type: :uuid, null: true, foreign_key: true
      t.string :channel, null: false, default: "whatsapp"
      t.string :external_user_id, null: false
      t.string :customer_name
      t.string :status, null: false, default: "open"
      t.datetime :opt_in_try_on_at
      t.datetime :last_message_at
      t.string :last_message_preview
      t.integer :unread_count, null: false, default: 0
      t.string :instagram_media_id
      t.timestamps
    end

    add_check_constraint :conversations, "channel IN ('instagram', 'whatsapp')",
                         name: "conversations_channel_valid"
    add_check_constraint :conversations, "status IN ('open', 'handoff', 'closed')",
                         name: "conversations_status_valid"
    add_index :conversations, [ :tenant_id, :channel, :external_user_id ],
              unique: true, name: "index_conversations_on_tenant_channel_user"
    add_index :conversations, [ :tenant_id, :branch_id, :status ]
    add_index :conversations, [ :tenant_id, :branch_id, :last_message_at ]
    add_index :conversations, [ :tenant_id, :product_variant_id ]
  end
end
