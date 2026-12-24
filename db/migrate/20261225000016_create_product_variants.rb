class CreateProductVariants < ActiveRecord::Migration[8.1]
  def change
    create_table :product_variants, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :product, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.string :sku, null: false
      t.string :color
      t.string :size
      t.integer :price_cents, null: false
      t.integer :stock_total, null: false, default: 0
      t.integer :stock_reserved, null: false, default: 0
      t.timestamps
    end
    add_check_constraint :product_variants, "price_cents >= 0", name: "product_variants_price_cents_non_negative"
    add_check_constraint :product_variants, "stock_total >= 0", name: "product_variants_stock_total_non_negative"
    add_check_constraint :product_variants, "stock_reserved >= 0",
                         name: "product_variants_stock_reserved_non_negative"
    add_check_constraint :product_variants, "stock_reserved <= stock_total",
                         name: "product_variants_stock_reserved_within_total"
    add_index :product_variants, [ :tenant_id, :branch_id, :sku ], unique: true
    add_index :product_variants, [ :tenant_id, :product_id ]
  end
end
