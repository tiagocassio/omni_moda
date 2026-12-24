class CreateProducts < ActiveRecord::Migration[8.1]
  def change
    create_table :products, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :category
      t.text :tags, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      t.column :embedding, "vector(768)"
      t.timestamps
    end
    add_index :products, [ :tenant_id, :slug ], unique: true
    add_index :products, [ :tenant_id, :active ]
    add_index :products, [ :tenant_id, :category ]
    add_index :products, :tags, using: :gin
    add_index :products, :embedding, using: :hnsw, opclass: :vector_cosine_ops
  end
end
