class CreateOrderItems < ActiveRecord::Migration[8.1]
  def change
    create_table :order_items, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :order, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :product_variant, type: :uuid, null: false, foreign_key: true
      t.string :sku_snapshot, null: false
      t.string :title_snapshot, null: false
      t.integer :quantity, null: false
      t.integer :unit_price_cents, null: false
      t.integer :total_price_cents, null: false

      t.timestamps
    end

    add_check_constraint :order_items, "quantity > 0", name: "order_items_quantity_positive"
    add_check_constraint :order_items, "unit_price_cents >= 0", name: "order_items_unit_price_cents_non_negative"
    add_check_constraint :order_items, "total_price_cents >= 0", name: "order_items_total_price_cents_non_negative"
    add_index :order_items, [ :tenant_id, :order_id ]
    add_index :order_items, [ :tenant_id, :product_variant_id ]
  end
end
