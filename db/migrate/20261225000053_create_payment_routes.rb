# frozen_string_literal: true

class CreatePaymentRoutes < ActiveRecord::Migration[8.1]
  def change
    create_table :payment_routes, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :payment_integration, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string :payment_method, null: false
      t.integer :priority, null: false
      t.boolean :enabled, null: false, default: true

      t.timestamps
    end

    add_check_constraint :payment_routes,
                         "payment_method IN ('pix', 'boleto', 'card', 'all')",
                         name: "payment_routes_payment_method_valid"
    add_check_constraint :payment_routes, "priority > 0", name: "payment_routes_priority_positive"
    add_index :payment_routes, [ :payment_method, :payment_integration_id ], unique: true,
                                                                              name: "index_payment_routes_on_method_and_integration"
    add_index :payment_routes, [ :payment_method, :priority ], unique: true,
                                                               where: "enabled = true",
                                                               name: "index_payment_routes_on_method_and_priority"
  end
end
