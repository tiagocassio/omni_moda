class CreateSocialPosts < ActiveRecord::Migration[8.1]
  def change
    create_table :social_posts, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :product, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.string :instagram_media_id
      t.string :instagram_container_id
      t.string :media_type, null: false, default: "image"
      t.string :status, null: false, default: "draft"
      t.text :caption
      t.string :permalink
      t.text :error_message
      t.datetime :published_at
      t.datetime :highlight_pinned_at
      t.string :highlight_category
      t.uuid :photo_attachment_ids, array: true, null: false, default: []
      t.string :video_url
      t.timestamps
    end
    add_check_constraint :social_posts,
                         "media_type IN ('image', 'carousel', 'reels', 'stories')",
                         name: "social_posts_media_type_valid"
    add_check_constraint :social_posts,
                         "status IN ('draft', 'creating_container', 'processing', 'published', 'failed')",
                         name: "social_posts_status_valid"
    add_index :social_posts, [ :tenant_id, :instagram_media_id ], unique: true,
              where: "instagram_media_id IS NOT NULL"
    add_index :social_posts, [ :tenant_id, :branch_id ]
    add_index :social_posts, [ :tenant_id, :media_type ]
    add_index :social_posts, [ :tenant_id, :status ]
  end
end
