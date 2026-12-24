module Admin
  class VariantsController < BaseController
    before_action :set_product
    before_action :set_variant

    def adjust_stock
      authorize @variant

      result = CommandBus.dispatch(
        Catalog::Commands::AdjustVariantStock,
        variant: @variant,
        stock_total: params[:stock_total]
      )

      if result.success
        respond_to do |format|
          format.turbo_stream do
            render turbo_stream: turbo_stream.replace(
              helpers.dom_id(@variant, :stock),
              partial: "admin/variants/stock",
              locals: { product: @product, variant: result.variant }
            )
          end
          format.html { redirect_to admin_product_path(@product), notice: t("admin.variants.flash.stock_updated") }
        end
      else
        redirect_to admin_product_path(@product), alert: t("admin.variants.flash.stock_invalid")
      end
    rescue Catalog::Errors::InvalidStockError
      redirect_to admin_product_path(@product), alert: t("admin.variants.flash.stock_invalid")
    end

    private

    def set_product
      @product = Current.tenant.products.find(params[:product_id])
    end

    def set_variant
      @variant = @product.product_variants.find(params[:id])
    end
  end
end
