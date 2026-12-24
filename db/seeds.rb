# Idempotent seed data for local development.
system_roles = RbacSeeder.seed_system!

demo_tenant = Tenant.find_or_create_by!(slug: "demo") do |tenant|
  tenant.name = "Loja Demo"
end

storefront_defaults = {
  whatsapp_phone: "5511999999999",
  instagram_handle: "loja.demo",
  bio: "Moda feminina com atendimento pelo WhatsApp e Direct."
}
changes = storefront_defaults.select { |field, value| demo_tenant.public_send(field).blank? && value.present? }
demo_tenant.update!(changes) if changes.any?

owner = User.find_or_initialize_by(email: "owner@omnimoda.test")
if owner.new_record?
  owner.name = "Owner Demo"
  owner.password = "password123"
  owner.save!
end

catalog = [
  {
    name: "Vestido Midi Floral",
    description: "Vestido midi em tecido leve com estampa floral e alças finas.",
    category: "Vestidos",
    tags: %w[verão festa floral],
    variants: [
      { sku: "VEST-FLR-P", color: "Preto", size: "P", price_cents: 15_990, stock_total: 4, stock_reserved: 0 },
      { sku: "VEST-FLR-M", color: "Preto", size: "M", price_cents: 15_990, stock_total: 2, stock_reserved: 2 },
      { sku: "VEST-FLR-G", color: "Vinho", size: "G", price_cents: 15_990, stock_total: 1, stock_reserved: 0 }
    ]
  },
  {
    name: "Calça Jeans Skinny",
    description: "Calça jeans skinny com elastano, cós alto e lavagem média.",
    category: "Calças",
    tags: %w[jeans básico],
    variants: [
      { sku: "CALCA-JNS-38", color: "Azul", size: "38", price_cents: 19_990, stock_total: 3, stock_reserved: 0 },
      { sku: "CALCA-JNS-40", color: "Azul", size: "40", price_cents: 19_990, stock_total: 1, stock_reserved: 1 }
    ]
  },
  {
    name: "Blusa Cropped Canelada",
    description: "Blusa cropped canelada com manga curta, perfeita para o dia a dia.",
    category: "Blusas",
    tags: %w[básico],
    variants: [
      { sku: "BLUSA-CRP-U", color: "Branco", size: "Único", price_cents: 8_990, stock_total: 6, stock_reserved: 0 }
    ]
  },
  {
    name: "Conjunto Alfaiataria",
    description: "Conjunto de alfaiataria com blazer e calça wide leg.",
    category: "Conjuntos",
    tags: %w[festa trabalho],
    variants: [
      { sku: "CJT-ALF-M", color: "Bege", size: "M", price_cents: 27_990, stock_total: 2, stock_reserved: 2 },
      { sku: "CJT-ALF-G", color: "Bege", size: "G", price_cents: 27_990, stock_total: 0, stock_reserved: 0 }
    ]
  }
]

OmniModa::TenantContext.with(demo_tenant) do
  headquarters = demo_tenant.headquarters_branch
  headquarters.update!(
    name: demo_tenant.name,
    slug: demo_tenant.slug,
    whatsapp_phone: demo_tenant.whatsapp_phone,
    instagram_handle: demo_tenant.instagram_handle
  )
  demo_tenant.update_columns(
    whatsapp_phone: headquarters.whatsapp_phone,
    instagram_handle: headquarters.instagram_handle
  )

  owner_role = system_roles.fetch("tenant_owner")
  membership = Membership.find_or_initialize_by(tenant: demo_tenant, user: owner)
  membership.role = owner_role
  membership.save!
  MembershipBranch.find_or_create_by!(tenant: demo_tenant, membership: membership, branch: headquarters)

  catalog.each do |attributes|
    slug = attributes[:name].parameterize
    product = demo_tenant.products.find_or_create_by!(slug: slug) do |record|
      record.name = attributes[:name]
      record.description = attributes[:description]
      record.category = attributes[:category]
      record.tags = attributes[:tags]
      record.active = true
    end

    attributes[:variants].each do |variant_attributes|
      product.product_variants.find_or_create_by!(sku: variant_attributes[:sku]) do |variant|
        variant.color = variant_attributes[:color]
        variant.size = variant_attributes[:size]
        variant.price_cents = variant_attributes[:price_cents]
        variant.stock_total = variant_attributes[:stock_total]
        variant.stock_reserved = variant_attributes[:stock_reserved]
      end
    end
  end

  puts "Seeded tenant=#{demo_tenant.slug} owner=#{owner.email} password=password123 " \
       "membership=#{membership.role.key} branches=#{Branch.count} products=#{Product.count} " \
       "storefront=/s/#{demo_tenant.slug}"
end
