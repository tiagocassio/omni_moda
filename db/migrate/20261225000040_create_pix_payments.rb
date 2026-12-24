class CreatePixPayments < ActiveRecord::Migration[8.1]
  def change
    create_table :pix_payments, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :order, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :provider, null: false, default: "stub"
      t.string :external_reference
      t.string :transaction_id
      t.text :qr_code_payload
      t.string :status, null: false, default: "pending"
      t.integer :amount_cents, null: false
      t.datetime :expires_at, null: false
      t.datetime :paid_at
      t.jsonb :raw_payload, null: false, default: {}

      t.timestamps
    end

    add_check_constraint :pix_payments,
                         "status IN ('pending', 'paid', 'expired', 'failed')",
                         name: "pix_payments_status_valid"
    add_check_constraint :pix_payments, "amount_cents >= 0", name: "pix_payments_amount_cents_non_negative"
    add_index :pix_payments, [ :tenant_id, :external_reference ], unique: true,
                                                                 where: "external_reference IS NOT NULL"
    add_index :pix_payments, [ :tenant_id, :branch_id, :status ]
    add_index :pix_payments, [ :tenant_id, :order_id ]
    add_index :pix_payments, [ :tenant_id, :order_id ], unique: true,
                                                        where: "status = 'pending'",
                                                        name: "index_pix_payments_one_pending_per_order"
    add_index :pix_payments, [ :tenant_id, :transaction_id ]
  end
end
