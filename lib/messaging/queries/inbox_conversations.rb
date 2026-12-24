# frozen_string_literal: true

module Messaging
  module Queries
    # Filtered conversation list for the admin inbox. Must run inside
    # OmniModa::TenantContext.with(tenant) so RLS enforces tenant and branch scope.
    class InboxConversations < ApplicationQuery
      Result = Data.define(:conversations, :counts)

      CONVERSATIONS_SQL = <<~SQL
        WITH filtered AS (
          SELECT c.id,
                 CASE WHEN projection.message_count > 0 THEN projection.unread_count ELSE c.unread_count END AS unread_count,
                 CASE WHEN projection.message_count > 0 THEN projection.last_message_preview ELSE c.last_message_preview END AS last_message_preview,
                 COALESCE(CASE WHEN projection.message_count > 0 THEN projection.last_message_at END, c.last_message_at) AS last_message_at,
                 CASE WHEN projection.message_count > 0 THEN projection.sku ELSE NULL END AS projected_sku,
                 CASE WHEN projection.message_count > 0 THEN projection.instagram_media_id ELSE NULL END AS projected_instagram_media_id,
                 c.created_at
          FROM conversations c
          LEFT JOIN LATERAL (
            SELECT
              COUNT(*) AS message_count,
              COUNT(*) FILTER (
                WHERE m.direction = 'inbound'
                  AND (last_out.created_at IS NULL OR m.created_at > last_out.created_at)
              ) AS unread_count,
              (
                ARRAY_AGG(COALESCE(NULLIF(m.content, ''), NULLIF(m.media_url, ''))
                  ORDER BY m.created_at DESC, m.id DESC)
                FILTER (WHERE COALESCE(NULLIF(m.content, ''), NULLIF(m.media_url, '')) IS NOT NULL)
              )[1] AS last_message_preview,
              MAX(m.created_at) AS last_message_at,
              (
                ARRAY_AGG(m.metadata->>'sku' ORDER BY m.created_at DESC, m.id DESC)
                FILTER (WHERE m.metadata->>'sku' IS NOT NULL)
              )[1] AS sku,
              (
                ARRAY_AGG(m.metadata->>'instagram_media_id' ORDER BY m.created_at DESC, m.id DESC)
                FILTER (WHERE m.metadata->>'instagram_media_id' IS NOT NULL)
              )[1] AS instagram_media_id
            FROM messages m
            LEFT JOIN LATERAL (
              SELECT MAX(o.created_at) AS created_at
              FROM messages o
              WHERE o.conversation_id = c.id AND o.direction = 'outbound'
            ) last_out ON TRUE
            WHERE m.conversation_id = c.id
          ) projection ON TRUE
          WHERE c.id IN ({{scope}})
            AND c.tenant_id = :tenant_id
            AND (:channel = '' OR c.channel = :channel)
            AND (:status = '' OR c.status = :status)
            AND (
              :q = ''
              OR c.customer_name ILIKE :pattern
              OR COALESCE(c.external_user_id, '') ILIKE :pattern
              OR COALESCE(c.last_message_preview, '') ILIKE :pattern
              OR COALESCE(projection.last_message_preview, '') ILIKE :pattern
            )
        )
        SELECT filtered.id, filtered.unread_count, filtered.last_message_preview, filtered.last_message_at,
               filtered.projected_sku, filtered.projected_instagram_media_id
        FROM filtered
        ORDER BY filtered.last_message_at DESC NULLS LAST, filtered.id DESC
      SQL

      COUNTS_SQL = <<~SQL
        WITH filtered AS (
          SELECT conversations.id, conversations.status
          FROM conversations
          WHERE conversations.id IN ({{scope}})
            AND conversations.tenant_id = :tenant_id
            AND (:channel = '' OR conversations.channel = :channel)
            AND (
              :q = ''
              OR conversations.customer_name ILIKE :pattern
              OR COALESCE(conversations.external_user_id, '') ILIKE :pattern
              OR COALESCE(conversations.last_message_preview, '') ILIKE :pattern
            )
        )
        SELECT filtered.status, COUNT(*) AS total
        FROM filtered
        GROUP BY filtered.status
      SQL

      private_constant :CONVERSATIONS_SQL, :COUNTS_SQL

      def initialize(scope:, tenant:, params: {})
        @scope = scope
        @tenant = tenant
        @params = normalize_params(params)
      end

      def call
        rows = select_all(CONVERSATIONS_SQL, conversation_binds)
        counts = select_all(COUNTS_SQL, count_binds).to_h { |row| [ row["status"], row["total"].to_i ] }
        Result.new(conversations: hydrate(rows), counts: counts)
      end

      private

      def conversation_binds
        {
          tenant_id: @tenant.id,
          channel: channel,
          status: status,
          q: q,
          pattern: pattern
        }
      end

      def count_binds
        {
          tenant_id: @tenant.id,
          channel: channel,
          q: q,
          pattern: pattern
        }
      end

      def hydrate(rows)
        return [] if rows.empty?

        ids = rows.map { |row| row["id"] }
        conversations_by_id = Conversation.includes(:branch, :product, :product_variant)
          .where(id: ids).index_by(&:id)
        rows.filter_map do |row|
          conversation = conversations_by_id[row["id"]]
          next if conversation.nil?

          conversation.apply_inbox_projection!(
            unread_count: row["unread_count"].to_i,
            last_message_preview: row["last_message_preview"].presence,
            last_message_at: row["last_message_at"].presence,
            sku: row["projected_sku"].presence,
            instagram_media_id: row["projected_instagram_media_id"].presence
          )
        end
      end

      def select_all(sql, binds)
        ActiveRecord::Base.connection.select_all(
          self.class.sanitize_with_fragments(sql, binds, scope: @scope.select(:id).to_sql)
        ).to_a
      end

      def normalize_params(params)
        raw = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
        raw.with_indifferent_access.slice(:channel, :status, :q)
      end

      def channel
        value = @params[:channel].to_s
        Conversation::CHANNELS.include?(value) ? value : ""
      end

      def status
        value = @params[:status].to_s
        Conversation::STATUSES.include?(value) ? value : ""
      end

      def q
        @params[:q].to_s.strip
      end

      def pattern
        "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
      end
    end
  end
end
