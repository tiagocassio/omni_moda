# frozen_string_literal: true

module Admin
  class ReservationsController < OrdersController
    def index
      authorize StockReservation
      load_summary
      render "admin/orders/index"
    end
  end
end
