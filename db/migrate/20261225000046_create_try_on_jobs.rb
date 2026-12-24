class CreateTryOnJobs < ActiveRecord::Migration[8.1]
  def change
    create_table :try_on_jobs, id: :uuid, default: -> { "uuidv7()" } do |t|
      t.references :tenant, type: :uuid, null: false, foreign_key: true
      t.references :branch, type: :uuid, null: false, foreign_key: true
      t.references :try_on_consent, type: :uuid, null: false, foreign_key: true
      t.references :conversation, type: :uuid, null: true, foreign_key: true
      t.references :product, type: :uuid, null: false, foreign_key: true
      t.references :product_variant, type: :uuid, null: true, foreign_key: true
      t.string :status, null: false, default: "pending_consent"
      t.string :provider, null: false, default: "stub"
      t.string :external_job_id
      t.text :error_message
      t.datetime :expires_at, null: false
      t.datetime :deleted_at
      t.datetime :completed_at
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_check_constraint :try_on_jobs,
                         "status IN ('pending_consent', 'queued', 'processing', 'completed', 'failed', 'expired', 'deleted')",
                         name: "try_on_jobs_status_valid"
    add_index :try_on_jobs, [ :tenant_id, :branch_id, :status ]
    add_index :try_on_jobs, [ :tenant_id, :try_on_consent_id ], name: "index_try_on_jobs_on_tenant_and_consent"
    add_index :try_on_jobs, [ :tenant_id, :status, :expires_at ]
    add_index :try_on_jobs, [ :tenant_id, :product_id ]
    add_index :try_on_jobs, [ :tenant_id, :conversation_id ]
    add_index :try_on_jobs, [ :tenant_id, :external_job_id ], unique: true,
              where: "external_job_id IS NOT NULL",
              name: "index_try_on_jobs_on_tenant_and_external_job_id"
  end
end
