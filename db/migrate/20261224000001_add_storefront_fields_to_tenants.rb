class AddStorefrontFieldsToTenants < ActiveRecord::Migration[8.1]
  def change
    add_column :tenants, :whatsapp_phone, :string
    add_column :tenants, :instagram_handle, :string
    add_column :tenants, :bio, :text
  end
end
