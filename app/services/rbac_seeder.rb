# frozen_string_literal: true

# Seeds the global permission catalog and system role templates. Tenant custom
# roles can extend these templates with their own tenant_id.
class RbacSeeder
  PERMISSIONS = {
    "products" => %w[read create update delete manage],
    "inventory" => %w[read update adjust_stock manage],
    "social_posts" => %w[read create update delete publish manage],
    "conversations" => %w[read reply manage],
    "agent_runs" => %w[read manage],
    "reservations" => %w[read manage],
    "orders" => %w[read create update delete manage],
    "try_on" => %w[read manage],
    "branches" => %w[read create update delete manage],
    "memberships" => %w[read create update delete manage],
    "settings" => %w[read update delete manage]
  }.freeze

  ALL_ACTIONS = PERMISSIONS.values.flatten.uniq.freeze

  ROLE_TEMPLATES = {
    "tenant_owner" => {
      scope_type: "tenant",
      grants: PERMISSIONS
    },
    "branch_manager" => {
      scope_type: "branch",
      grants: {
        "products" => %w[read create update delete],
        "inventory" => %w[read update adjust_stock],
        "social_posts" => %w[read create update delete publish],
        "conversations" => %w[read reply manage],
        "agent_runs" => %w[read manage],
        "reservations" => %w[read manage],
        "orders" => %w[read create update manage],
        "try_on" => %w[read manage],
        "branches" => %w[read update],
        "memberships" => %w[read],
        "settings" => %w[read]
      }
    },
    "sales_attendant" => {
      scope_type: "branch",
      grants: {
        "products" => %w[read],
        "inventory" => %w[read],
        "social_posts" => %w[read create update publish],
        "conversations" => %w[read reply],
        "reservations" => %w[read],
        "orders" => %w[read create update],
        "try_on" => %w[read],
        "branches" => %w[read]
      }
    },
    "stock_operator" => {
      scope_type: "branch",
      grants: {
        "products" => %w[read],
        "inventory" => %w[read adjust_stock],
        "branches" => %w[read]
      }
    }
  }.freeze

  def self.seed_system!
    PERMISSIONS.each do |key, actions|
      permission = Permission.find_or_create_by!(key: key) do |record|
        record.resource = key
        record.description = I18n.t("rbac.permissions.#{key}", default: key.humanize)
      end
      actions.each do |action|
        PermissionAction.find_or_create_by!(permission: permission, action: action)
      end
    end

    ROLE_TEMPLATES.each_with_object({}) do |(key, template), roles|
      role = Role.find_or_create_by!(tenant_id: nil, key: key) do |record|
        record.name = I18n.t("rbac.roles.#{key}.name", default: key.humanize)
        record.description = I18n.t("rbac.roles.#{key}.description", default: "")
        record.scope_type = template[:scope_type]
      end

      template[:grants].each do |permission_key, actions|
        permission = Permission.find_by!(key: permission_key)
        actions.each do |action|
          permission_action = PermissionAction.find_by!(permission: permission, action: action)
          RolePermission.find_or_create_by!(role: role, permission_action: permission_action)
        end
      end

      roles[key] = role
    end
  end
end
