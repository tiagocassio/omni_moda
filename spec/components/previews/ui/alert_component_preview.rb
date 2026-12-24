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

  def soft
    render Ui::AlertComponent.new(message: I18n.t("flash.signed_in"), variant: :success, style: :soft)
  end

  def outline
    render Ui::AlertComponent.new(message: I18n.t("flash.membership_required"), variant: :warning, style: :outline)
  end

  def dash
    render Ui::AlertComponent.new(message: I18n.t("flash.authentication_required"), variant: :info, style: :dash)
  end

  def with_title
    render Ui::AlertComponent.new(
      title: I18n.t("design_system.alert_title"),
      message: I18n.t("design_system.alert_description"),
      variant: :info,
      direction: :responsive
    )
  end
end
