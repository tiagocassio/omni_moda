class CreateOrders < ActiveRecord::Migration[8.1]
  def change
    create_table :orders, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :conversation, type: :uuid, null: true, foreign_key: true
      t.references :stock_reservation, type: :uuid, null: true, foreign_key: true
      t.string :code, null: false
      t.string :customer_name, null: false
      t.string :customer_contact, null: false
      t.string :channel, null: false, default: "storefront"
      t.string :status, null: false, default: "pending_payment"
      t.integer :subtotal_cents, null: false, default: 0
      t.integer :total_cents, null: false, default: 0
      t.datetime :paid_at
      t.jsonb :metadata, null: false, default: {}
      t.string :idempotency_key, limit: 255

      t.timestamps
    end

    add_check_constraint :orders,
                         "channel IN ('storefront', 'whatsapp', 'instagram', 'admin')",
                         name: "orders_channel_valid"
    add_check_constraint :orders,
                         "status IN ('pending_payment', 'paid', 'fulfilled', 'cancelled', 'expired')",
                         name: "orders_status_valid"
    add_check_constraint :orders, "subtotal_cents >= 0", name: "orders_subtotal_cents_non_negative"
    add_check_constraint :orders, "total_cents >= 0", name: "orders_total_cents_non_negative"
    add_index :orders, [ :tenant_id, :code ], unique: true
    add_index :orders, [ :tenant_id, :branch_id, :status ]
    add_index :orders, [ :tenant_id, :conversation_id ]
    add_index :orders, [ :tenant_id, :created_at ]
    add_index :orders, [ :tenant_id, :idempotency_key ], unique: true,
                                                         where: "idempotency_key IS NOT NULL",
                                                         name: "index_orders_on_tenant_id_and_idempotency_key"
  end
end
