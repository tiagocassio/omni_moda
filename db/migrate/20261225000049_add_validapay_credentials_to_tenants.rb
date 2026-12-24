class AddValidapayCredentialsToTenants < ActiveRecord::Migration[8.1]
  def change
    add_column :tenants, :payment_provider, :string
    add_column :tenants, :validapay_client_id, :text
    add_column :tenants, :validapay_client_secret, :text
    add_column :tenants, :validapay_webhook_secret, :text
  end
end
