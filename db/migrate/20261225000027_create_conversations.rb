class CreateConversations < ActiveRecord::Migration[8.1]
  def change
    create_table :conversations, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :product, type: :uuid, null: true, foreign_key: true
      t.references :product_variant, type: :uuid, null: true, foreign_key: true
      t.string :channel, null: false, default: "whatsapp"
      t.string :status, null: false, default: "open"
      t.string :external_thread_id, null: false
      t.string :contact_external_id, null: false
      t.string :contact_name
      t.string :ig_media_id
      t.datetime :last_message_at
      t.string :last_message_preview
      t.integer :unread_count, null: false, default: 0
      t.timestamps
    end

    add_check_constraint :conversations, "channel IN ('instagram', 'whatsapp')",
                         name: "conversations_channel_valid"
    add_check_constraint :conversations,
                         "status IN ('open', 'pending', 'handoff_requested', 'closed')",
                         name: "conversations_status_valid"
    add_index :conversations, [ :tenant_id, :branch_id, :channel, :external_thread_id ],
              unique: true, name: "index_conversations_on_branch_channel_thread"
    add_index :conversations, [ :tenant_id, :branch_id, :status ]
    add_index :conversations, [ :tenant_id, :branch_id, :last_message_at ]
    add_index :conversations, [ :tenant_id, :product_variant_id ]
  end
end
