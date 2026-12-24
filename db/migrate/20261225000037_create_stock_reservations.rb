class CreateStockReservations < ActiveRecord::Migration[8.1]
  def change
    create_table :stock_reservations, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :product_variant, type: :uuid, null: false, foreign_key: true
      t.references :conversation, type: :uuid, null: true, foreign_key: true
      t.string :external_customer_reference, null: false
      t.integer :quantity, null: false
      t.string :status, null: false, default: "active"
      t.datetime :expires_at, null: false
      t.datetime :released_at
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_check_constraint :stock_reservations, "quantity > 0", name: "stock_reservations_quantity_positive"
    add_check_constraint :stock_reservations,
                         "status IN ('active', 'converted', 'expired', 'cancelled')",
                         name: "stock_reservations_status_valid"
    add_index :stock_reservations, [ :tenant_id, :branch_id, :status ]
    add_index :stock_reservations, [ :tenant_id, :product_variant_id, :status ]
    add_index :stock_reservations, [ :tenant_id, :status, :expires_at ]
    add_index :stock_reservations, [ :tenant_id, :conversation_id ]
    add_index :stock_reservations, [ :tenant_id, :external_customer_reference ]
  end
end
