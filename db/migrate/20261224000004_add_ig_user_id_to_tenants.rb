class AddIgUserIdToTenants < ActiveRecord::Migration[8.1]
  def change
    # Instagram professional account id used by the Content Publishing API.
    add_column :tenants, :ig_user_id, :string
  end
end
