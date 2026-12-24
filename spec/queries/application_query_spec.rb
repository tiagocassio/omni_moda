require "rails_helper"

RSpec.describe ApplicationQuery do
  describe ".sanitize_with_fragments" do
    it "binds template values and inserts fragments untouched" do
      fragment = "SELECT ':literal' AS text, '?' AS mark"
      sql = described_class.sanitize_with_fragments(
        "WITH rows AS ({{rows}}) SELECT text, mark, :value AS value FROM rows",
        { value: "{{rows}}" },
        rows: fragment
      )

      expect(ActiveRecord::Base.connection.select_rows(sql)).to eq([ [ ":literal", "?", "{{rows}}" ] ])
    end

    it "rejects unknown fragments" do
      expect do
        described_class.sanitize_with_fragments("WITH rows AS ({{rows}}) SELECT 1", {}, other: "SELECT 1")
      end.to raise_error(KeyError)
    end
  end

  it "dispatches a query class through QueryBus" do
    result_class = Data.define(:value)
    query_class = Class.new(described_class) do
      define_method(:initialize) { |value:| @value = value }
      define_method(:call) { result_class.new(value: @value) }
    end

    expect(QueryBus.ask(query_class, value: 42).value).to eq(42)
  end
end
