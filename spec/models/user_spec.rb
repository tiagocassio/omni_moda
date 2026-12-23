require "rails_helper"

RSpec.describe User, type: :model do
  it "normalizes the email" do
    user = create(:user, email: "  Owner@Example.COM ")

    expect(user.email).to eq("owner@example.com")
  end

  it "requires a unique email" do
    create(:user, email: "owner@example.com")

    expect(build(:user, email: "owner@example.com")).not_to be_valid
  end

  it "requires a password of at least 8 characters" do
    expect(build(:user, password: "short")).not_to be_valid
  end

  it "authenticates with the password" do
    user = create(:user, password: "password123")

    expect(user.authenticate("password123")).to eq(user)
    expect(user.authenticate("wrong-password")).to be(false)
  end

  it "is not a platform super admin by default" do
    expect(create(:user)).not_to be_super_admin
    expect(create(:user, :admin)).to be_super_admin
  end
end
