# frozen_string_literal: true

module Admin
  class OrdersController < BaseController
    before_action :set_order, only: %i[show confirm_payment cancel]

    def index
      authorize Order
      load_summary
    end

    def show
      authorize @order
    end

    def confirm_payment
      authorize @order, :manage?

      payment = @order.pix_payment
      if payment.nil?
        redirect_to admin_order_path(@order), alert: t("admin.orders.flash.no_pix_payment")
        return
      end

      result = CommandBus.dispatch(
        Checkout::Commands::ConfirmPixPayment,
        pix_payment: payment,
        payload: {
          "confirmed_by" => "admin",
          "admin_user_id" => current_user&.id
        }.compact
      )

      if result.success
        redirect_to admin_order_path(@order), notice: t("admin.orders.flash.payment_confirmed")
      else
        redirect_to admin_order_path(@order), alert: result.error.presence || t("admin.orders.flash.payment_failed")
      end
    end

    def cancel
      authorize @order, :manage?

      result = CommandBus.dispatch(
        Checkout::Commands::CancelOrder,
        order: @order,
        reason: params[:reason].presence || t("admin.orders.flash.cancel_default_reason")
      )

      if result.success
        redirect_to admin_order_path(@order), notice: t("admin.orders.flash.cancelled")
      else
        redirect_to admin_order_path(@order), alert: result.error.presence || t("admin.orders.flash.cancel_failed")
      end
    end

    protected

    def load_summary
      @result = QueryBus.ask(
        Checkout::Queries::OrdersSummary,
        scope: Current.tenant.orders,
        tenant: Current.tenant,
        params: params,
        reservation_scope: Current.tenant.stock_reservations
      )
      @orders = @result.orders
      @counts = @result.counts
      @reservations = @result.reservations
      @reservation_counts = @result.reservation_counts
      @total_cents = @result.total_cents
      @branches = Current.tenant.branches.order(:name)
    end

    private

    def set_order
      @order = Current.tenant.orders
        .includes(:conversation, :branch, :stock_reservation, :order_items, :pix_payment)
        .find(params[:id])
    end
  end
end
