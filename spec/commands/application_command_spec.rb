require "rails_helper"

RSpec.describe ApplicationCommand do
  let(:tenant) { create(:tenant) }

  let(:result_class) { Data.define(:outcome) }
  let(:command_class) do
    result = result_class
    Class.new(described_class) do
      define_method(:initialize) do |tenant:, name:, rollback: false|
        @tenant = tenant
        @name = name
        @rollback = rollback
      end

      define_method(:call) do
        write_transaction(requires_new: true) do
          Product.create!(tenant: @tenant, name: @name)
          raise ActiveRecord::Rollback if @rollback
        end

        result.new(outcome: :done)
      end
    end
  end

  it "dispatches a command class through CommandBus" do
    within_tenant(tenant) do
      result = CommandBus.dispatch(command_class, tenant: tenant, name: "Vestido Midi")

      expect(result.outcome).to eq(:done)
      expect(Product.where(name: "Vestido Midi").count).to eq(1)
    end
  end

  it "rolls back the command savepoint on ActiveRecord::Rollback and keeps the tenant context usable" do
    within_tenant(tenant) do
      command_class.call(tenant: tenant, name: "Vestido Rollback", rollback: true)

      expect(Product.where(name: "Vestido Rollback")).to be_empty
      expect(Product.count).to eq(0)
    end
  end

  it "fails closed when there is no tenant context" do
    expect do
      command_class.call(tenant: tenant, name: "Sem contexto")
    end.to raise_error(ActiveRecord::StatementInvalid)
  end
end
