# Idempotent seed data for local development.
demo_tenant = Tenant.find_or_create_by!(slug: "demo") do |tenant|
  tenant.name = "Loja Demo"
end

owner = User.find_or_initialize_by(email: "owner@omnimoda.test")
if owner.new_record?
  owner.name = "Owner Demo"
  owner.password = "password123"
  owner.save!
end

TenantContext.with_tenant(demo_tenant) do
  membership = Membership.find_or_create_by!(tenant: demo_tenant, user: owner) do |record|
    record.role = "owner"
  end

  puts "Seeded tenant=#{demo_tenant.slug} owner=#{owner.email} password=password123 membership=#{membership.role}"
end
