# frozen_string_literal: true

class CreatePaymentAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :payment_attempts, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, null: false, foreign_key: true, type: :uuid
      t.references :branch, null: false, foreign_key: true, type: :uuid
      t.references :order, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :pix_payment, null: true, foreign_key: { on_delete: :nullify }, type: :uuid
      t.references :payment_integration, null: true, foreign_key: { on_delete: :nullify }, type: :uuid
      t.string :payment_method, null: false
      t.string :provider, null: false
      t.string :status, null: false, default: "pending"
      t.string :external_reference
      t.string :transaction_id
      t.string :error_code
      t.text :error_message
      t.integer :duration_milliseconds
      t.jsonb :metadata, null: false, default: {}
      t.datetime :started_at, null: false
      t.datetime :finished_at

      t.timestamps
    end

    add_check_constraint :payment_attempts,
                         "status IN ('pending', 'succeeded', 'failed', 'unknown')",
                         name: "payment_attempts_status_valid"
    add_check_constraint :payment_attempts,
                         "payment_method IN ('pix', 'boleto', 'card')",
                         name: "payment_attempts_payment_method_valid"
    add_check_constraint :payment_attempts, "duration_milliseconds IS NULL OR duration_milliseconds >= 0",
                         name: "payment_attempts_duration_non_negative"
    add_index :payment_attempts, [ :tenant_id, :branch_id, :status ]
    add_index :payment_attempts, [ :tenant_id, :order_id, :started_at ]
  end
end
