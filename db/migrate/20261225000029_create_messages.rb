class CreateMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :messages, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :conversation, type: :uuid, null: false, foreign_key: true
      t.string :direction, null: false
      t.string :status, null: false, default: "received"
      t.text :content, null: false, default: ""
      t.string :media_url
      t.string :external_message_id
      t.string :sender_name
      t.jsonb :metadata, null: false, default: {}
      t.datetime :sent_at
      t.datetime :received_at
      t.text :error_message
      t.timestamps
    end

    add_check_constraint :messages, "direction IN ('inbound', 'outbound')",
                         name: "messages_direction_valid"
    add_check_constraint :messages, "status IN ('received', 'queued', 'sent', 'failed')",
                         name: "messages_status_valid"
    add_index :messages, [ :tenant_id, :external_message_id ], unique: true,
              where: "external_message_id IS NOT NULL",
              name: "index_messages_on_tenant_external_id"
    add_index :messages, [ :conversation_id, :created_at ]
    add_index :messages, [ :tenant_id, :branch_id, :status ]
  end
end
