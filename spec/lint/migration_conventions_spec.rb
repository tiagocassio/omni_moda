# frozen_string_literal: true

require "rails_helper"

# The domain schema has no production data yet, so migrations must stay
# create-table/RLS batches and must not name columns after external tools.
RSpec.describe "Migration conventions" do
  INCREMENTAL_DSL = /\b(add_column|remove_column|remove_columns|change_table|update_table|rename_column|rename_table|change_column|add_reference|remove_reference|add_belongs_to|remove_belongs_to|add_timestamps|remove_timestamps)\b/
  VENDOR_PREFIXES = %w[wuzapi validapay asaas pagarme pagar_me openai gemini anthropic stripe mercado_pago twilio].freeze
  ABBREVIATION_TOKENS = %w[txid ig img ms ref usr acct num qty amt desc cat sec tok cred param params prev curr info ver dur lat msg req res err addr tel org dept temp src dest doc tryon].freeze
  COLUMN_COLUMNS = /\At\.\w+\s+:([a-z][a-z0-9_]*)/
  STRUCTURE_COLUMN = /^\s{4}([a-z][a-z0-9_]*)\s+(?:character|text|boolean|jsonb|integer|bigint|uuid|timestamp|numeric|date)/

  def relative(path)
    Pathname(path).relative_path_from(Rails.root).to_s
  end

  def abbreviated?(column)
    (column.split("_") & ABBREVIATION_TOKENS).any?
  end

  it "keeps only table-creation and RLS migrations without incremental DDL" do
    migration_paths = Dir[Rails.root.join("db/migrate/*.rb")].sort
    names = migration_paths.map { |path| File.basename(path) }
    offenders = migration_paths.select do |path|
      File.read(path).match?(INCREMENTAL_DSL)
    end

    expect(names).to all(match(/\A\d+_(create|enable)_/))
    expect(offenders.map { |path| relative(path) }).to be_empty
  end

  it "does not name database columns after external tools" do
    offenders = []

    Dir[Rails.root.join("db/migrate/*.rb")].sort.each do |path|
      File.readlines(path).each_with_index do |line, index|
        column = line[COLUMN_COLUMNS, 1]
        next unless column && VENDOR_PREFIXES.any? { |prefix| column.start_with?("#{prefix}_") }

        offenders << "#{relative(path)}:#{index + 1} #{column}"
      end
    end

    File.readlines(Rails.root.join("db/structure.sql")).each_with_index do |line, index|
      column = line[STRUCTURE_COLUMN, 1]
      next unless column && VENDOR_PREFIXES.any? { |prefix| column.start_with?("#{prefix}_") }

      offenders << "db/structure.sql:#{index + 1} #{column}"
    end

    expect(offenders).to be_empty, "External tool names in database columns:\n#{offenders.join("\n")}"
  end

  it "does not abbreviate database column names" do
    offenders = []

    Dir[Rails.root.join("db/migrate/*.rb")].sort.each do |path|
      File.readlines(path).each_with_index do |line, index|
        column = line[COLUMN_COLUMNS, 1]
        next unless column && abbreviated?(column)

        offenders << "#{relative(path)}:#{index + 1} #{column}"
      end
    end

    File.readlines(Rails.root.join("db/structure.sql")).each_with_index do |line, index|
      column = line[STRUCTURE_COLUMN, 1]
      next unless column && abbreviated?(column)

      offenders << "db/structure.sql:#{index + 1} #{column}"
    end

    expect(offenders).to be_empty, "Abbreviated database columns:\n#{offenders.join("\n")}"
  end
end
