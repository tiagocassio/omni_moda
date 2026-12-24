# frozen_string_literal: true

module Messaging
  module Queries
    # Filtered conversation list for the admin inbox. Must run inside
    # OmniModa::TenantContext.with(tenant) so RLS enforces tenant and branch scope.
    class InboxConversations < ApplicationQuery
      Result = Data.define(:conversations, :counts)

      CONVERSATIONS_SQL = <<~SQL
        WITH filtered AS (
          SELECT conversations.id, conversations.last_message_at, conversations.created_at
          FROM conversations
          WHERE conversations.id IN ({{scope}})
            AND conversations.tenant_id = :tenant_id
            AND (:channel = '' OR conversations.channel = :channel)
            AND (:status = '' OR conversations.status = :status)
            AND (
              :q = ''
              OR conversations.contact_name ILIKE :pattern
              OR COALESCE(conversations.contact_external_id, '') ILIKE :pattern
              OR COALESCE(conversations.last_message_preview, '') ILIKE :pattern
            )
        )
        SELECT filtered.id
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
              OR conversations.contact_name ILIKE :pattern
              OR COALESCE(conversations.contact_external_id, '') ILIKE :pattern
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
        ids = select_all(CONVERSATIONS_SQL, conversation_binds).map { |row| row["id"].to_i }
        counts = select_all(COUNTS_SQL, count_binds).to_h { |row| [ row["status"], row["total"].to_i ] }
        Result.new(conversations: hydrate(ids), counts: counts)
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

      def hydrate(ids)
        return [] if ids.empty?

        conversations_by_id = Conversation.includes(:branch, :product, :product_variant)
          .where(id: ids).index_by(&:id)
        ids.filter_map { |id| conversations_by_id[id] }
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
