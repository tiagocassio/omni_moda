# frozen_string_literal: true

module Admin
  class SettingsController < Admin::BaseController
    before_action :set_tenant

    def show
      authorize @tenant
    end

    def update
      authorize @tenant
      result = CommandBus.dispatch(
        Settings::Commands::UpdatePaymentSettings,
        tenant: @tenant,
        attributes: settings_params
      )
      if result.success
        redirect_to admin_settings_path, notice: t("admin.settings.flash.updated")
      else
        flash.now[:alert] = result.error.presence || t("admin.settings.flash.failed")
        render :show, status: :unprocessable_content
      end
    end

    private

    def set_tenant
      @tenant = current_tenant
    end

    def settings_params
      permitted = params.permit(
        tenant: %i[
          payment_provider validapay_client_id validapay_client_secret
          validapay_webhook_secret clear_validapay_credentials
        ]
      )
      (permitted[:tenant] || {}).to_h
    end
  end
end
