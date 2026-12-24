class CreateTryOnConsents < ActiveRecord::Migration[8.1]
  def change
    create_table :try_on_consents, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :conversation, type: :uuid, null: true, foreign_key: true
      t.string :channel, null: false
      t.string :external_user_id, null: false
      t.string :consent_version, null: false
      t.datetime :granted_at, null: false
      t.datetime :revoked_at
      t.datetime :expires_at
      t.string :ip_hash
      t.string :user_agent_hash
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_check_constraint :try_on_consents,
                         "channel IN ('instagram', 'whatsapp', 'storefront')",
                         name: "try_on_consents_channel_valid"
    add_index :try_on_consents, [ :tenant_id, :branch_id, :channel, :external_user_id ],
              name: "index_try_on_consents_on_scope_and_external_user"
    add_index :try_on_consents, [ :tenant_id, :channel, :external_user_id, :revoked_at ],
              name: "index_try_on_consents_on_active_lookup"
    add_index :try_on_consents, [ :tenant_id, :conversation_id ]
    add_index :try_on_consents, [ :tenant_id, :expires_at ]
  end
end
