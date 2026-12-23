class CreateProducts < ActiveRecord::Migration[8.1]
  def change
    create_table :products do |t|
      t.references :tenant, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :category
      t.text :tags, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      # Catalog embedding for semantic search (dimensions configured by EMBEDDING_DIMENSIONS).
      t.vector :embedding, limit: embedding_dimensions

      t.timestamps
    end

    add_index :products, [ :tenant_id, :slug ], unique: true
    add_index :products, [ :tenant_id, :category ]
    add_index :products, [ :tenant_id, :active ]
    add_index :products, :tags, using: :gin
    add_index :products, :embedding, using: :hnsw, opclass: :vector_cosine_ops

    reversible do |direction|
      direction.up { enable_tenant_rls :products }
      direction.down { disable_tenant_rls :products }
    end
  end

  private
    def embedding_dimensions
      ENV.fetch("EMBEDDING_DIMENSIONS", 768).to_i
    end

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
