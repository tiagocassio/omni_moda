# frozen_string_literal: true

class Ui::ModalComponentPreview < ViewComponent::Preview
  def open_modal
    render Ui::ModalComponent.new(
      title: I18n.t("design_system.modal_title"),
      open: true
    ) do
      I18n.t("design_system.modal_body")
    end
  end

  def with_actions
    render Ui::ModalComponent.new(
      title: I18n.t("design_system.modal_title"),
      open: true,
      actions: I18n.t("design_system.modal_confirm")
    ) do
      I18n.t("design_system.modal_body")
    end
  end
end
