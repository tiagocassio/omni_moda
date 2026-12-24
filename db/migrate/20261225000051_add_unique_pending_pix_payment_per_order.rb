class AddUniquePendingPixPaymentPerOrder < ActiveRecord::Migration[8.1]
  def change
    add_index :pix_payments, [ :tenant_id, :order_id ], unique: true,
                                                           where: "status = 'pending'",
                                                           name: "index_pix_payments_one_pending_per_order"
  end
end
