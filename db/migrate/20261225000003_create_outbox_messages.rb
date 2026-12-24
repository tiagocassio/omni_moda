# frozen_string_literal: true

class CreateOutboxMessages < ActiveRecord::Migration[8.1]
  def up
    create_table :outbox_messages, id: :uuid do |t|
      t.uuid :domain_event_id, null: false
      t.bigint :tenant_id, null: false
      t.string :topic, null: false
      t.string :event_type, null: false
      t.jsonb :payload, null: false, default: {}
      t.string :status, null: false, default: "pending"
      t.datetime :published_at
      t.text :last_error
      t.datetime :publishing_claimed_at
      t.datetime :kafka_sent_at
      t.boolean :permanent_failure, null: false, default: false
      t.integer :publish_attempts, null: false, default: 0

      t.timestamps
    end

    add_index :outbox_messages, :status
    add_index :outbox_messages, :domain_event_id, unique: true
    add_index :outbox_messages, :tenant_id
    add_index :outbox_messages, :publishing_claimed_at,
              where: "status = 'publishing'",
              name: "index_outbox_messages_on_publishing_claimed_at"
    add_index :outbox_messages,
              %i[status permanent_failure updated_at],
              where: "status = 'failed' AND permanent_failure = FALSE",
              name: "index_outbox_messages_on_retryable_failed"
    add_foreign_key :outbox_messages, :tenants

    OmniModa::TenantRlsPolicies.enable!(:outbox_messages, connection: connection)
  end

  def down
    drop_table :outbox_messages
  end
end
