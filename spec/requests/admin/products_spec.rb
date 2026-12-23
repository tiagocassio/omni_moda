require "rails_helper"

RSpec.describe "Admin products", type: :request do
  let!(:tenant) { create(:tenant, slug: "demo", name: "Loja Demo") }
  let(:owner) { create(:user, email: "owner@example.com", password: "password123", name: "Owner") }
  let(:staff) { create(:user, email: "staff@example.com", password: "password123", name: "Staff") }
  let(:outsider) { create(:user, email: "outsider@example.com", password: "password123", name: "Outsider") }
  let!(:product) { create(:product, tenant: tenant, name: "Vestido Midi", category: "Vestidos") }
  let!(:variant) do
    create(:product_variant, product: product, sku: "VEST-001", price_cents: 15_990, stock_total: 4, stock_reserved: 1)
  end

  before do
    host! "demo.example.com"
    create_membership(tenant: tenant, user: owner, role: "owner")
    create_membership(tenant: tenant, user: staff, role: "staff")
    create_membership(tenant: create(:tenant, slug: "other"), user: outsider, role: "owner")
  end

  def sign_in(user, password: "password123")
    post session_path, params: { email: user.email, password: password }
  end

  describe "GET /admin/products" do
    it "redirects guests to the login page" do
      get admin_products_path

      expect(response).to redirect_to(login_path)
    end

    it "lists products with available stock and price range" do
      sign_in(owner)

      get admin_products_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Vestido Midi")
      expect(response.body).to include("R$ 159,90")
      expect(response.body).to include("3")
      expect(response.body).to include("Vestidos")
    end

    it "allows staff to access the catalog" do
      sign_in(staff)

      get admin_products_path

      expect(response).to have_http_status(:ok)
    end

    it "allows a platform super admin without a membership" do
      admin = create(:user, :admin, email: "admin@example.com", password: "password123")
      sign_in(admin)

      get admin_products_path

      expect(response).to have_http_status(:ok)
    end

    it "denies a user who belongs to another store" do
      sign_in(owner)
      host! "other.example.com"

      get admin_products_path

      expect(response).to redirect_to(login_path)
    end

    it "filters by category" do
      create(:product, tenant: tenant, name: "Calça Jeans", category: "Calças")
      sign_in(owner)

      get admin_products_path, params: { category: "Calças" }

      expect(response.body).to include("Calça Jeans")
      expect(response.body).not_to include("Vestido Midi")
    end

    it "filters by active status" do
      create(:product, :inactive, tenant: tenant, name: "Vestido Antigo")
      sign_in(owner)

      get admin_products_path, params: { status: "active" }
      expect(response.body).to include("Vestido Midi")
      expect(response.body).not_to include("Vestido Antigo")

      get admin_products_path, params: { status: "inactive" }
      expect(response.body).to include("Vestido Antigo")
      expect(response.body).not_to include("Vestido Midi")
    end

    it "searches by name and SKU" do
      other = create(:product, tenant: tenant, name: "Saia Longa")
      create(:product_variant, product: other, sku: "SAIA-777")
      sign_in(owner)

      get admin_products_path, params: { q: "vest-001" }
      expect(response.body).to include("Vestido Midi")
      expect(response.body).not_to include("Saia Longa")

      get admin_products_path, params: { q: "saia-777" }
      expect(response.body).to include("Saia Longa")
      expect(response.body).not_to include("Vestido Midi")
    end
  end

  describe "GET /admin/products/new" do
    it "renders the product form with the nested variants controller" do
      sign_in(owner)

      get new_admin_product_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Novo produto")
      expect(response.body).to include('data-controller="nested-form"')
    end
  end

  describe "POST /admin/products" do
    let(:valid_params) do
      {
        product: {
          name: "Saia Midi",
          category: "Saias",
          description: "Saia leve para o verão",
          tags_list: "verão, festa",
          active: "1",
          photos: [ fixture_file_upload("spec/fixtures/files/sample.png", "image/png") ],
          product_variants_attributes: {
            "0" => { sku: "SAIA-001", color: "Preto", size: "M", price: "129,90", stock_total: "3" },
            "1" => { sku: "SAIA-002", color: "Branco", size: "G", price: "149.90", stock_total: "0" },
            "2" => { sku: "", color: "", size: "", price: "", stock_total: "0" }
          }
        }
      }
    end

    it "creates the product with variants and photos for an owner" do
      sign_in(owner)

      expect do
        post admin_products_path, params: valid_params
      end.to change { within_tenant(tenant) { Product.count } }.by(1)
        .and change { within_tenant(tenant) { ProductVariant.count } }.by(2)
        .and have_enqueued_job(Catalog::GenerateProductEmbeddingJob)

      created = within_tenant(tenant) { Product.find_by!(slug: "saia-midi") }
      expect(response).to redirect_to(admin_product_path(created))

      within_tenant(tenant) do
        created.reload
        expect(created.name).to eq("Saia Midi")
        expect(created.category).to eq("Saias")
        expect(created.tags).to eq(%w[verão festa])
        expect(created.photos).to be_attached

        variants = created.product_variants.order(:sku)
        expect(variants.map(&:sku)).to eq(%w[SAIA-001 SAIA-002])
        expect(variants.first.price_cents).to eq(12_990)
        expect(variants.first.stock_total).to eq(3)
        expect(variants.last.price_cents).to eq(14_990)
      end
    end

    it "allows staff to create products" do
      sign_in(staff)

      expect do
        post admin_products_path, params: valid_params
      end.to change { within_tenant(tenant) { Product.count } }.by(1)

      expect(response).to have_http_status(:found)
    end

    it "re-renders the form with errors when invalid" do
      sign_in(owner)

      expect do
        post admin_products_path, params: {
          product: { name: "", product_variants_attributes: { "0" => { sku: "X-1", price: "10", stock_total: "1" } } }
        }
      end.not_to change { within_tenant(tenant) { Product.count } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Não foi possível salvar o produto")
    end

    it "rejects invalid variant prices" do
      sign_in(owner)

      expect do
        post admin_products_path, params: {
          product: {
            name: "Produto Inválido",
            product_variants_attributes: { "0" => { sku: "INV-1", price: "abc", stock_total: "1" } }
          }
        }
      end.not_to change { within_tenant(tenant) { Product.count } }

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "GET /admin/products/:id" do
    it "shows product details and inline stock forms" do
      sign_in(owner)

      get admin_product_path(product)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Vestido Midi")
      expect(response.body).to include("VEST-001")
      expect(response.body).to include("Disponível: 3")
    end

    it "returns 404 for a product from another tenant" do
      other_product = create(:product, tenant: create(:tenant, slug: "other-two"))
      sign_in(owner)

      get admin_product_path(other_product)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /admin/products/:id/edit" do
    it "renders the product with its variants" do
      sign_in(owner)

      get edit_admin_product_path(product)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Editar produto")
      expect(response.body).to include("VEST-001")
    end
  end

  describe "PATCH /admin/products/:id" do
    let!(:second_variant) { create(:product_variant, product: product, sku: "VEST-002", stock_total: 2) }

    it "updates the product, nested variants and removes marked rows" do
      sign_in(owner)

      patch admin_product_path(product), params: {
        product: {
          name: "Vestido Midi Atualizado",
          tags_list: "verão, novo",
          product_variants_attributes: {
            "0" => { id: variant.id, sku: "VEST-001", stock_total: "10" },
            "1" => { id: second_variant.id, sku: "VEST-002", _destroy: "1" },
            "2" => { sku: "VEST-003", color: "Azul", size: "P", price: "99,90", stock_total: "1" }
          }
        }
      }

      expect(response).to redirect_to(admin_product_path(product))

      within_tenant(tenant) do
        product.reload
        expect(product.name).to eq("Vestido Midi Atualizado")
        expect(product.tags).to eq(%w[verão novo])
        expect(product.product_variants.find(variant.id).stock_total).to eq(10)
        expect(product.product_variants.exists?(second_variant.id)).to be(false)
        expect(product.product_variants.find_by!(sku: "VEST-003").price_cents).to eq(9_990)
      end
    end

    it "re-renders the form when invalid" do
      sign_in(owner)

      patch admin_product_path(product), params: { product: { name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "allows staff to update" do
      sign_in(staff)

      patch admin_product_path(product), params: { product: { name: "Vestido Staff" } }

      expect(response).to redirect_to(admin_product_path(product))
      expect(within_tenant(tenant) { product.reload.name }).to eq("Vestido Staff")
    end
  end

  describe "DELETE /admin/products/:id" do
    it "destroys the product and its variants" do
      sign_in(owner)

      expect do
        delete admin_product_path(product)
      end.to change { within_tenant(tenant) { Product.count } }.by(-1)
        .and change { within_tenant(tenant) { ProductVariant.count } }.by(-1)

      expect(response).to redirect_to(admin_products_path)
    end
  end

  describe "PATCH /admin/products/:product_id/variants/:id/adjust_stock" do
    it "updates the stock total for an owner" do
      sign_in(owner)

      patch adjust_stock_admin_product_variant_path(product, variant), params: { stock_total: "9" }

      expect(response).to redirect_to(admin_product_path(product))
      expect(within_tenant(tenant) { variant.reload.stock_total }).to eq(9)
    end

    it "allows staff to adjust stock" do
      sign_in(staff)

      patch adjust_stock_admin_product_variant_path(product, variant), params: { stock_total: "6" }

      expect(response).to redirect_to(admin_product_path(product))
      expect(within_tenant(tenant) { variant.reload.stock_total }).to eq(6)
    end

    it "replaces the turbo frame for turbo stream requests" do
      sign_in(owner)

      patch adjust_stock_admin_product_variant_path(product, variant),
            params: { stock_total: "9" },
            headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include("turbo-stream")
      expect(response.body).to include("Disponível: 8")
    end

    it "rejects invalid or negative stock values" do
      sign_in(owner)

      patch adjust_stock_admin_product_variant_path(product, variant), params: { stock_total: "-3" }
      expect(response).to redirect_to(admin_product_path(product))
      expect(flash[:alert]).to eq("Informe um estoque válido (número inteiro maior ou igual a zero).")

      patch adjust_stock_admin_product_variant_path(product, variant), params: { stock_total: "abc" }
      expect(response).to redirect_to(admin_product_path(product))

      expect(within_tenant(tenant) { variant.reload.stock_total }).to eq(4)
    end

    it "returns 404 for a variant from another tenant" do
      other_variant = create(:product_variant, product: create(:product, tenant: create(:tenant, slug: "third")))
      sign_in(owner)

      patch adjust_stock_admin_product_variant_path(product, other_variant), params: { stock_total: "1" }

      expect(response).to have_http_status(:not_found)
    end
  end
end
