module Admin
  class ProductsController < BaseController
    before_action :set_product, only: %i[show edit update destroy]

    def index
      authorize Product

      result = QueryBus.ask(
        AdminProductCatalog,
        scope: Current.tenant.products,
        tenant: Current.tenant,
        params: params
      )
      @products = result.products
      @categories = result.categories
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

      result = CommandBus.dispatch(Catalog::Commands::CreateProduct, product: @product, tenant: Current.tenant)
      @product = result.product

      if result.success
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

      result = CommandBus.dispatch(Catalog::Commands::UpdateProduct, product: @product, attributes: product_params)
      @product = result.product

      if result.success
        redirect_to admin_product_path(@product), notice: t("admin.products.flash.updated")
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      authorize @product

      result = CommandBus.dispatch(Catalog::Commands::DestroyProduct, product: @product)
      if result.success
        redirect_to admin_products_path, notice: t("admin.products.flash.destroyed")
      else
        redirect_to admin_product_path(@product), alert: @product.errors.full_messages.to_sentence
      end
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
