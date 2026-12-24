# frozen_string_literal: true

class AddPaymentSettingsToBranches < ActiveRecord::Migration[8.1]
  def change
    add_column :branches, :payment_settings, :text
  end
end
