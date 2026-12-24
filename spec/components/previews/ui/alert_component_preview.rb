# frozen_string_literal: true

class Ui::AlertComponentPreview < ViewComponent::Preview
  def success
    render Ui::AlertComponent.new(message: I18n.t("flash.signed_in"), variant: :success)
  end

  def error
    render Ui::AlertComponent.new(message: I18n.t("flash.invalid_credentials"), variant: :error)
  end

  def info
    render Ui::AlertComponent.new(message: I18n.t("flash.authentication_required"), variant: :info)
  end

  def warning
    render Ui::AlertComponent.new(message: I18n.t("flash.membership_required"), variant: :warning)
  end
end
