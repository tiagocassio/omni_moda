module Social
  # Publishes a SocialPost to Instagram using the official two-step Content
  # Publishing flow. This job only owns tenant context, polling re-enqueue and
  # retry handling; Social::Commands::PublishProduct performs every database
  # write and API interaction for the post.
  #
  # Polling is driven by re-enqueueing this job with a backoff, never by sleeping
  # inside the worker. Rate limits and network errors are retried with backoff;
  # once retries are exhausted the post is marked failed through
  # Social::Commands::MarkPostFailed with a sanitized error message.
  class PublishProductJob < ApplicationJob
    queue_as :default

    MAX_POLL_ATTEMPTS = Social::Commands::PublishProduct::MAX_POLL_ATTEMPTS
    POLL_INTERVAL = 10.seconds

    retry_on Social::InstagramClient::RateLimitError, wait: :polynomially_longer, attempts: 5 do |job, error|
      job.fail_permanently(job.arguments[0], job.arguments[1], error)
    end

    retry_on Social::InstagramClient::NetworkError, wait: :polynomially_longer, attempts: 5 do |job, error|
      job.fail_permanently(job.arguments[0], job.arguments[1], error)
    end

    def perform(social_post_id, tenant_id, poll_attempts = 0)
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      outcome = OmniModa::TenantContext.with(tenant) do
        post = tenant.social_posts.find_by(id: social_post_id)
        next :skipped if post.nil? || post.published?

        result = CommandBus.dispatch(
          Social::Commands::PublishProduct,
          post: post,
          tenant: tenant,
          poll_attempts: poll_attempts
        )
        result.outcome
      end

      if outcome == :poll_requested
        self.class.set(wait: POLL_INTERVAL).perform_later(social_post_id, tenant_id, poll_attempts + 1)
      end
    end

    # Invoked by the retry_on blocks once the retry attempts are exhausted.
    def fail_permanently(social_post_id, tenant_id, error)
      tenant = Tenant.find_by(id: tenant_id)
      return if tenant.nil?

      OmniModa::TenantContext.with(tenant) do
        post = tenant.social_posts.find_by(id: social_post_id)
        next if post.nil?

        CommandBus.dispatch(Social::Commands::MarkPostFailed, post: post, message: error.message)
      end
    end
  end
end
