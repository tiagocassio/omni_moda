require "rails_helper"

RSpec.describe Social::Commands::RetryPublish do
  let(:tenant) { create(:tenant) }
  let(:product) { create(:product, tenant: tenant) }

  before { clear_enqueued_jobs }

  it "resets a failed post and enqueues the publish job again" do
    post = create(:social_post, :failed, tenant: tenant, product: product, instagram_container_id: "stale")

    result = within_tenant(tenant) do
      CommandBus.dispatch(described_class, post: post)
    end

    expect(result.success).to be(true)
    within_tenant(tenant) do
      post.reload
      expect(post).to be_draft
      expect(post.error_message).to be_nil
      expect(post.instagram_container_id).to be_nil
    end
    expect(Social::PublishProductJob).to have_been_enqueued.with(post.id, tenant.id)
  end

  it "raises a typed transition error when the post has not failed" do
    post = create(:social_post, tenant: tenant, product: product, status: :published)

    within_tenant(tenant) do
      expect do
        described_class.call(post: post)
      end.to raise_error(Social::Errors::InvalidTransitionError) { |error| expect(error.code).to eq(:only_failed) }
    end
    expect(Social::PublishProductJob).not_to have_been_enqueued
  end
end
