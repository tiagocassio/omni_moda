# frozen_string_literal: true

class CreatePaymentIntegrations < ActiveRecord::Migration[8.1]
  def change
    create_table :payment_integrations, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.string :provider, null: false
      t.boolean :active, null: false, default: false
      t.jsonb :settings, null: false, default: {}
      t.text :credentials

      t.timestamps
    end

    add_index :payment_integrations, :provider, unique: true
  end
end
