class CreateProductVariants < ActiveRecord::Migration[8.1]
  def change
    create_table :product_variants do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :product, null: false, foreign_key: true
      t.string :sku, null: false
      t.string :color
      t.string :size
      t.integer :price_cents, null: false
      t.integer :stock_total, null: false, default: 0
      t.integer :stock_reserved, null: false, default: 0

      t.timestamps
    end

    add_index :product_variants, [ :tenant_id, :sku ], unique: true

    add_check_constraint :product_variants, "stock_reserved <= stock_total",
                         name: "product_variants_stock_reserved_within_total"
    add_check_constraint :product_variants, "stock_total >= 0",
                         name: "product_variants_stock_total_non_negative"
    add_check_constraint :product_variants, "stock_reserved >= 0",
                         name: "product_variants_stock_reserved_non_negative"
    add_check_constraint :product_variants, "price_cents >= 0",
                         name: "product_variants_price_cents_non_negative"

    reversible do |direction|
      direction.up { enable_tenant_rls :product_variants }
      direction.down { disable_tenant_rls :product_variants }
    end
  end

  private
    def enable_tenant_rls(table)
      execute <<~SQL
        ALTER TABLE #{table} ENABLE ROW LEVEL SECURITY;
        ALTER TABLE #{table} FORCE ROW LEVEL SECURITY;
        CREATE POLICY tenant_isolation ON #{table}
          USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint)
          WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint);
      SQL
    end

    def disable_tenant_rls(table)
      execute "DROP POLICY IF EXISTS tenant_isolation ON #{table}"
      execute "ALTER TABLE #{table} NO FORCE ROW LEVEL SECURITY"
      execute "ALTER TABLE #{table} DISABLE ROW LEVEL SECURITY"
    end
end
