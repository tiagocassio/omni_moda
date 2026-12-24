module Admin
  class ProductsController < BaseController
    before_action :set_product, only: %i[show edit update destroy]

    def index
      authorize Product

      scope = Current.tenant.products.with_attached_photos.includes(:product_variants).order(created_at: :desc)
      scope = scope.where(category: params[:category]) if params[:category].present?
      scope = scope.where(active: params[:status] == "active") if params[:status].in?(%w[active inactive])
      scope = scope.search(params[:q]) if params[:q].present?

      @products = scope
      @categories = Current.tenant.products.where.not(category: [ nil, "" ]).distinct.order(:category).pluck(:category)
    end

    def show
      authorize @product

      @social_posts = @product.social_posts.recent.limit(5)
      @new_social_post = @product.social_posts.build(tenant: Current.tenant)
      @suggested_caption = Social::CaptionBuilder.call(product: @product, tenant: Current.tenant)
    end

    def new
      @product = Current.tenant.products.build
      @product.product_variants.build
      authorize @product
    end

    def create
      @product = Current.tenant.products.build(product_params)
      authorize @product

      if @product.save
        redirect_to admin_product_path(@product), notice: t("admin.products.flash.created")
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
      authorize @product
    end

    def update
      authorize @product

      if @product.update(product_params)
        redirect_to admin_product_path(@product), notice: t("admin.products.flash.updated")
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      authorize @product
      @product.destroy!
      redirect_to admin_products_path, notice: t("admin.products.flash.destroyed")
    end

    private

    def set_product
      @product = Current.tenant.products.find(params[:id])
    end

    def product_params
      params.require(:product).permit(
        :name, :description, :category, :tags_list, :active,
        photos: [],
        product_variants_attributes: %i[id sku color size price stock_total _destroy]
      )
    end
  end
end
