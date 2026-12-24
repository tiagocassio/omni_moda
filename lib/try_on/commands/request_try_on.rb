# frozen_string_literal: true

module TryOn
  module Commands
    class RequestTryOn < ApplicationCommand
      Result = Data.define(:success, :try_on_job, :error) do
        def job
          try_on_job
        end
      end

      DEFAULT_RETENTION_HOURS = 24

      def initialize(tenant: nil, branch: nil, conversation: nil, product: nil, product_id: nil,
                     product_variant: nil, product_variant_id: nil, variant: nil, variant_id: nil,
                     try_on_consent: nil, consent: nil, consent_id: nil, source_photo: nil, photo: nil,
                     external_user_id: nil, external_customer_reference: nil, channel: nil,
                     consent_version: nil, retention_hours: nil, expires_at: nil, provider: nil,
                     metadata: {})
        @conversation = conversation
        @product = product
        @product_id = product_id
        @product_variant = product_variant || variant
        @product_variant_id = product_variant_id || variant_id
        @try_on_consent = try_on_consent || consent
        @consent_id = consent_id || @try_on_consent&.id
        @source_photo = source_photo || photo
        @external_user_id = (external_user_id.presence || external_customer_reference.presence ||
          conversation&.external_user_id).to_s.strip.presence
        @channel = channel.presence || conversation&.channel.presence || "storefront"
        @consent_version = consent_version.to_s.strip.presence
        @retention_hours = (retention_hours || ENV.fetch("TRY_ON_RETENTION_HOURS", DEFAULT_RETENTION_HOURS)).to_f
        @expires_at = expires_at || (Time.current + @retention_hours.hours)
        @provider = (provider.presence || ENV["TRY_ON_PROVIDER"].presence ||
          (Rails.env.production? ? "gemini_image" : "stub")).to_s.strip.downcase
        @metadata = metadata.to_h.deep_stringify_keys
        @tenant = tenant || conversation&.tenant || @product&.tenant || @product_variant&.tenant || Current.tenant
        @branch = branch || conversation&.branch || @product_variant&.branch || Current.branch
      end

      def call
        error = validate_inputs
        return Result.new(success: false, try_on_job: nil, error: error) if error

        result = nil
        write_transaction do
          result = create_try_on_job
        end
        enqueue_process_job(result.try_on_job) if result&.success && result.try_on_job&.queued?
        result
      rescue ActiveRecord::RecordInvalid, ActiveRecord::StatementInvalid, ActiveStorage::Error => e
        Result.new(success: false, try_on_job: nil, error: e.message)
      end

      private

      def validate_inputs
        return "tenant is required" if @tenant.nil?
        return "branch is required" unless branch.present?
        return "product is required" if @product.nil? && @product_id.blank?
        return "invalid retention hours" unless @retention_hours.positive?

        nil
      end

      def branch
        @branch ||= @tenant&.headquarters_branch
      end

      def create_try_on_job
        product = resolve_product
        return failure("product not found") if product.nil?
        return failure("product does not belong to tenant") unless product.tenant_id == @tenant.id

        variant = resolve_variant(product)
        return failure("product variant does not belong to product") if variant == :mismatch

        channel = @channel.to_s.strip
        return failure("invalid channel") unless TryOnConsent::CHANNELS.include?(channel)

        consent = resolve_active_consent(channel)
        return failure("active LGPD consent is required for virtual try-on") if consent.nil?

        job = build_job(product, variant, consent, channel)
        job.save!
        attach_source_photo(job)
        record_requested_event(job)
        Result.new(success: true, try_on_job: job, error: nil)
      end

      def resolve_product
        return @product if @product.present?

        return nil if @product_id.blank?

        Product.find_by(id: @product_id)
      end

      def resolve_variant(product)
        variant =
          if @product_variant.present?
            ProductVariant.find_by(id: @product_variant.id)
          elsif @product_variant_id.present?
            ProductVariant.find_by(id: @product_variant_id)
          end
        return nil if variant.nil?
        return :mismatch unless variant.tenant_id == @tenant.id && variant.product_id == product.id

        variant
      end

      def resolve_active_consent(channel)
        if @consent_id.present?
          consent = TryOnConsent.lock.find_by(id: @consent_id)
          return nil if consent.nil?
          return nil unless consent.tenant_id == @tenant.id && consent.branch_id == branch.id
          return nil unless consent.active?
          return nil if @consent_version.present? && consent.consent_version != @consent_version

          @external_user_id = consent.external_user_id if @external_user_id.blank?
          return consent
        end

        return nil if @external_user_id.blank?

        TryOnConsent.active
          .where(
            tenant_id: @tenant.id,
            branch_id: branch.id,
            channel: channel,
            external_user_id: @external_user_id
          )
          .recent
          .first
          .tap { |consent| consent&.lock! }
      end

      def build_job(product, variant, consent, channel)
        effective_conversation = @conversation || consent.conversation
        TryOnJob.new(
          tenant: @tenant,
          branch: branch,
          try_on_consent: consent,
          conversation: effective_conversation,
          product: product,
          product_variant: variant,
          status: "queued",
          provider: @provider,
          expires_at: @expires_at,
          metadata: @metadata.merge(
            "consent_version" => consent.consent_version,
            "channel" => channel
          )
        )
      end

      def attach_source_photo(job)
        return if @source_photo.blank?

        upload = normalize_upload(@source_photo)
        job.source_photo.attach(io: upload[:io], filename: upload[:filename], content_type: upload[:content_type])
        job.save!
      end

      def normalize_upload(upload)
        if upload.is_a?(Hash)
          normalized = upload.to_h.symbolize_keys
          filename = (normalized[:filename] || "source-photo").to_s
          io = normalized[:io] || normalized[:file] || normalized[:tempfile]
          io.rewind if io.respond_to?(:rewind)
          content_type = normalized[:content_type].presence || infer_content_type(filename)
          { io: io, filename: filename, content_type: content_type }
        elsif upload.respond_to?(:tempfile) && upload.respond_to?(:original_filename)
          filename = upload.original_filename.to_s.presence || "source-photo"
          content_type = upload.respond_to?(:content_type) ? upload.content_type.presence : nil
          io = upload.tempfile
          io.rewind if io.respond_to?(:rewind)
          { io: io, filename: filename, content_type: content_type || infer_content_type(filename) }
        elsif upload.respond_to?(:read)
          filename = upload.respond_to?(:original_filename) ? upload.original_filename.to_s : "source-photo"
          content_type = upload.respond_to?(:content_type) ? upload.content_type : nil
          { io: upload, filename: filename.presence || "source-photo",
            content_type: content_type.presence || infer_content_type(filename) }
        else
          filename = File.basename(upload.to_s)
          io = File.open(upload, "rb")
          { io: io, filename: filename, content_type: infer_content_type(filename) }
        end
      end

      def infer_content_type(filename)
        case File.extname(filename.to_s).downcase
        when ".png" then "image/png"
        when ".jpg", ".jpeg" then "image/jpeg"
        when ".webp" then "image/webp"
        else "application/octet-stream"
        end
      end

      def enqueue_process_job(job)
        TryOn::ProcessJob.perform_later(job.id, @tenant.id)
      end

      def record_requested_event(job)
        CommandBus.dispatch(
          RecordDomainEvent,
          event_type: OmniModa::KafkaTopics::TRY_ON_REQUESTED_EVENT,
          aggregate_type: "TryOnJob",
          aggregate_id: job.id,
          payload: {
            try_on_job_id: job.id,
            consent_id: job.try_on_consent_id,
            branch_id: job.branch_id,
            conversation_id: job.conversation_id,
            product_id: job.product_id,
            product_variant_id: job.product_variant_id,
            status: job.status,
            provider: job.provider,
            expires_at: job.expires_at&.iso8601
          }.compact,
          branch_id: job.branch_id
        )
      end

      def failure(message)
        Result.new(success: false, try_on_job: nil, error: message)
      end
    end
  end
end
