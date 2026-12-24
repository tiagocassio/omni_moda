# frozen_string_literal: true

class RemovePaymentColumnsFromTenants < ActiveRecord::Migration[8.1]
  def up
    remove_columns :tenants,
                   :payment_api_key, :payment_webhook_secret, :payment_provider,
                   :validapay_client_id, :validapay_client_secret, :validapay_webhook_secret
  end

  def down
    change_table :tenants, bulk: true do |t|
      t.text :payment_api_key
      t.text :payment_webhook_secret
      t.string :payment_provider
      t.text :validapay_client_id
      t.text :validapay_client_secret
      t.text :validapay_webhook_secret
    end
  end
end
