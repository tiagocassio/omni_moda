class AddIdempotencyKeyToOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :idempotency_key, :string, limit: 255
    add_index :orders, [ :tenant_id, :idempotency_key ], unique: true,
                                                          where: "idempotency_key IS NOT NULL",
                                                          name: "index_orders_on_tenant_id_and_idempotency_key"
  end
end
