# frozen_string_literal: true

class CreateDomainEvents < ActiveRecord::Migration[8.1]
  def up
    create_table :domain_events, id: :uuid do |t|
      t.bigint :tenant_id, null: false
      t.string :aggregate_type, null: false
      t.bigint :aggregate_id, null: false
      t.string :event_type, null: false
      t.jsonb :payload, null: false, default: {}
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.bigint :version, null: false

      t.timestamps
    end

    add_index :domain_events, [ :aggregate_type, :aggregate_id, :version ],
              unique: true, name: "index_domain_events_on_aggregate_version"
    add_index :domain_events, :tenant_id
    add_index :domain_events, :event_type
    add_index :domain_events, :occurred_at
    add_foreign_key :domain_events, :tenants

    OmniModa::TenantRlsPolicies.enable!(:domain_events, connection: connection)
  end

  def down
    drop_table :domain_events
  end
end
