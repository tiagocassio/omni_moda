# frozen_string_literal: true

class CreateOmniModaDomainSchema < ActiveRecord::Migration[8.1]
  def up
    create_global_tables
    create_branch_tables
    create_rbac_tables
    create_catalog_tables
    create_social_tables
    create_eventing_tables

    OmniModa::DomainEventVersionFunction.install(connection)
    OmniModa::TenantRlsPolicies.ensure!(connection: connection)
  end

  def down
    OmniModa::DomainEventVersionFunction.drop(connection)
    drop_table :platform_outbox_messages
    drop_table :platform_events
    drop_table :kafka_processed_events
    drop_table :outbox_messages
    drop_table :domain_events
    drop_table :social_posts
    drop_table :product_variants
    drop_table :products
    drop_table :membership_branches
    drop_table :memberships
    drop_table :role_permissions
    drop_table :roles
    drop_table :permission_actions
    drop_table :permissions
    drop_table :branches
    drop_table :users
    drop_table :tenants
  end

  private

  def create_global_tables
    create_table :tenants do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :whatsapp_driver, null: false, default: "wuzapi"
      t.text :instagram_access_token
      t.text :instagram_app_secret
      t.text :instagram_webhook_verify_token
      t.text :whatsapp_access_token
      t.text :whatsapp_webhook_secret
      t.text :payment_api_key
      t.text :payment_webhook_secret
      t.string :whatsapp_phone
      t.string :instagram_handle
      t.text :bio
      t.string :ig_user_id
      t.timestamps
    end
    add_index :tenants, :slug, unique: true

    create_table :users do |t|
      t.string :email, null: false
      t.string :name, null: false
      t.string :password_digest, null: false
      t.boolean :admin, null: false, default: false
      t.timestamps
    end
    add_index :users, :email, unique: true
  end

  def create_branch_tables
    create_table :branches do |t|
      t.references :tenant, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.string :code
      t.boolean :is_headquarters, null: false, default: false
      t.string :whatsapp_phone
      t.string :instagram_handle
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :branches, [ :tenant_id, :slug ], unique: true
    add_index :branches, [ :tenant_id, :code ], unique: true, where: "code IS NOT NULL"
    add_index :branches, [ :tenant_id, :is_headquarters ],
              unique: true, where: "is_headquarters = TRUE",
              name: "index_branches_on_tenant_single_headquarters"
    add_index :branches, [ :tenant_id, :active ]
  end

  def create_rbac_tables
    create_table :permissions do |t|
      t.string :key, null: false
      t.string :resource, null: false
      t.string :description
      t.timestamps
    end
    add_index :permissions, :key, unique: true

    create_table :permission_actions do |t|
      t.references :permission, null: false, foreign_key: true
      t.string :action, null: false
      t.timestamps
    end
    add_index :permission_actions, [ :permission_id, :action ], unique: true

    create_table :roles do |t|
      t.references :tenant, null: true, foreign_key: true
      t.string :name, null: false
      t.string :key, null: false
      t.string :description
      t.string :scope_type, null: false, default: "tenant"
      t.timestamps
    end
    add_check_constraint :roles, "scope_type IN ('tenant', 'branch')", name: "roles_scope_type_valid"
    add_index :roles, :key, unique: true, where: "tenant_id IS NULL", name: "index_roles_on_global_key"
    add_index :roles, [ :tenant_id, :key ], unique: true, where: "tenant_id IS NOT NULL"

    create_table :role_permissions do |t|
      t.references :role, null: false, foreign_key: true
      t.references :permission_action, null: false, foreign_key: true
      t.timestamps
    end
    add_index :role_permissions, [ :role_id, :permission_action_id ], unique: true,
              name: "index_role_permissions_on_role_and_action"

    create_table :memberships do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :role, null: false, foreign_key: true
      t.timestamps
    end
    add_index :memberships, [ :tenant_id, :user_id ], unique: true

    create_table :membership_branches do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :membership, null: false, foreign_key: true
      t.references :branch, null: false, foreign_key: true
      t.timestamps
    end
    add_index :membership_branches, [ :membership_id, :branch_id ], unique: true
    add_index :membership_branches, [ :tenant_id, :branch_id ]
  end

  def create_catalog_tables
    create_table :products do |t|
      t.references :tenant, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :category
      t.text :tags, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      t.column :embedding, "vector(768)"
      t.timestamps
    end
    add_index :products, [ :tenant_id, :slug ], unique: true
    add_index :products, [ :tenant_id, :active ]
    add_index :products, [ :tenant_id, :category ]
    add_index :products, :tags, using: :gin
    add_index :products, :embedding, using: :hnsw, opclass: :vector_cosine_ops

    create_table :product_variants do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :product, null: false, foreign_key: true
      t.references :branch, null: false, foreign_key: true
      t.string :sku, null: false
      t.string :color
      t.string :size
      t.integer :price_cents, null: false
      t.integer :stock_total, null: false, default: 0
      t.integer :stock_reserved, null: false, default: 0
      t.timestamps
    end
    add_check_constraint :product_variants, "price_cents >= 0", name: "product_variants_price_cents_non_negative"
    add_check_constraint :product_variants, "stock_total >= 0", name: "product_variants_stock_total_non_negative"
    add_check_constraint :product_variants, "stock_reserved >= 0",
                         name: "product_variants_stock_reserved_non_negative"
    add_check_constraint :product_variants, "stock_reserved <= stock_total",
                         name: "product_variants_stock_reserved_within_total"
    add_index :product_variants, [ :tenant_id, :branch_id, :sku ], unique: true
    add_index :product_variants, [ :tenant_id, :product_id ]
  end

  def create_social_tables
    create_table :social_posts do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :product, null: false, foreign_key: true
      t.references :branch, null: false, foreign_key: true
      t.string :ig_media_id
      t.string :ig_container_id
      t.string :media_type, null: false, default: "image"
      t.string :status, null: false, default: "draft"
      t.text :caption
      t.string :permalink
      t.text :error_message
      t.datetime :published_at
      t.datetime :highlight_pinned_at
      t.string :highlight_category
      t.bigint :photo_attachment_ids, array: true, null: false, default: []
      t.string :video_url
      t.timestamps
    end
    add_check_constraint :social_posts,
                         "media_type IN ('image', 'carousel', 'reels', 'stories')",
                         name: "social_posts_media_type_valid"
    add_check_constraint :social_posts,
                         "status IN ('draft', 'creating_container', 'processing', 'published', 'failed')",
                         name: "social_posts_status_valid"
    add_index :social_posts, [ :tenant_id, :ig_media_id ], unique: true,
              where: "ig_media_id IS NOT NULL"
    add_index :social_posts, [ :tenant_id, :branch_id ]
    add_index :social_posts, [ :tenant_id, :media_type ]
    add_index :social_posts, [ :tenant_id, :status ]
  end

  def create_eventing_tables
    create_table :domain_events, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :tenant, null: false, foreign_key: true
      t.string :aggregate_type, null: false
      t.bigint :aggregate_id, null: false
      t.string :event_type, null: false
      t.jsonb :payload, null: false, default: {}
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.bigint :version, null: false
      t.timestamps
    end
    add_index :domain_events, [ :aggregate_type, :aggregate_id, :version ], unique: true,
              name: "index_domain_events_on_aggregate_version"
    add_index :domain_events, :event_type
    add_index :domain_events, :occurred_at

    create_table :outbox_messages, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :domain_event_id, null: false
      t.references :tenant, null: false, foreign_key: true
      t.string :topic, null: false
      t.string :event_type, null: false
      t.jsonb :payload, null: false, default: {}
      t.string :status, null: false, default: "pending"
      t.datetime :published_at
      t.text :last_error
      t.datetime :publishing_claimed_at
      t.datetime :kafka_sent_at
      t.boolean :permanent_failure, null: false, default: false
      t.integer :publish_attempts, null: false, default: 0
      t.timestamps
    end
    add_index :outbox_messages, :domain_event_id, unique: true
    add_index :outbox_messages, :status
    add_index :outbox_messages, :publishing_claimed_at,
              where: "status = 'publishing'",
              name: "index_outbox_messages_on_publishing_claimed_at"
    add_index :outbox_messages, [ :status, :permanent_failure, :updated_at ],
              where: "status = 'failed' AND permanent_failure = FALSE",
              name: "index_outbox_messages_on_retryable_failed"

    create_table :kafka_processed_events, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :event_id, null: false
      t.string :topic, null: false
      t.string :consumer_group, null: false
      t.datetime :processed_at, null: false
      t.timestamps
    end
    add_index :kafka_processed_events, [ :event_id, :topic, :consumer_group ], unique: true,
              name: "index_kafka_processed_events_on_idempotency"

    create_table :platform_events, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string :aggregate_type, null: false
      t.bigint :aggregate_id, null: false
      t.string :event_type, null: false
      t.jsonb :payload, null: false, default: {}
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.bigint :version, null: false
      t.timestamps
    end
    add_index :platform_events, [ :aggregate_type, :aggregate_id, :version ], unique: true,
              name: "index_platform_events_on_aggregate_version"
    add_index :platform_events, :event_type
    add_index :platform_events, :occurred_at

    create_table :platform_outbox_messages, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :platform_event_id, null: false
      t.string :topic, null: false
      t.string :event_type, null: false
      t.jsonb :payload, null: false, default: {}
      t.string :status, null: false, default: "pending"
      t.datetime :published_at
      t.text :last_error
      t.datetime :publishing_claimed_at
      t.datetime :kafka_sent_at
      t.boolean :permanent_failure, null: false, default: false
      t.integer :publish_attempts, null: false, default: 0
      t.timestamps
    end
    add_index :platform_outbox_messages, :platform_event_id, unique: true
    add_index :platform_outbox_messages, :status
    add_index :platform_outbox_messages, :publishing_claimed_at,
              where: "status = 'publishing'",
              name: "index_platform_outbox_messages_on_publishing_claimed_at"
    add_index :platform_outbox_messages, [ :status, :permanent_failure, :updated_at ],
              where: "status = 'failed' AND permanent_failure = FALSE",
              name: "index_platform_outbox_messages_on_retryable_failed"
  end
end
