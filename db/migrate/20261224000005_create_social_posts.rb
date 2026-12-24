class CreateSocialPosts < ActiveRecord::Migration[8.1]
  def change
    create_table :social_posts do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :product, null: false, foreign_key: true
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

    add_index :social_posts, [ :tenant_id, :ig_media_id ], unique: true, where: "ig_media_id IS NOT NULL"
    add_index :social_posts, [ :tenant_id, :status ]
    add_index :social_posts, [ :tenant_id, :media_type ]
    add_check_constraint :social_posts,
                         "media_type IN ('image', 'carousel', 'reels', 'stories')",
                         name: "social_posts_media_type_valid"
    add_check_constraint :social_posts,
                         "status IN ('draft', 'creating_container', 'processing', 'published', 'failed')",
                         name: "social_posts_status_valid"

    reversible do |direction|
      direction.up { enable_tenant_rls :social_posts }
      direction.down { disable_tenant_rls :social_posts }
    end
  end

  private
    def enable_tenant_rls(table)
      execute <<~SQL
        ALTER TABLE #{table} ENABLE ROW LEVEL SECURITY;
        ALTER TABLE #{table} FORCE ROW LEVEL SECURITY;
        CREATE POLICY tenant_isolation ON #{table}
          USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint)
          WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::bigint);
      SQL
    end

    def disable_tenant_rls(table)
      execute "DROP POLICY IF EXISTS tenant_isolation ON #{table}"
      execute "ALTER TABLE #{table} NO FORCE ROW LEVEL SECURITY"
      execute "ALTER TABLE #{table} DISABLE ROW LEVEL SECURITY"
    end
end
