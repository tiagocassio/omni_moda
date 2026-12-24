# frozen_string_literal: true

class ApplicationQuery
  def self.call(**kwargs)
    new(**kwargs).call
  end

  # Sanitizes `template` with `binds` and only then inserts the prebuilt SQL
  # fragments (for example `relation.to_sql`), marked in the template as
  # `{{name}}`. A literal inside the fragment (`:text`, `?`) is never read as a
  # placeholder. The placeholders become a random token before sanitization, so
  # a bind value cannot be mistaken for them either.
  def self.sanitize_with_fragments(template, binds = {}, **fragments)
    nonce = SecureRandom.hex(8)
    marked = template.gsub(/\{\{(\w+)\}\}/) { "__fragment_#{nonce}_#{Regexp.last_match(1)}__" }
    sql = binds.empty? ? marked : ActiveRecord::Base.sanitize_sql_array([ marked, binds ])
    sql.gsub(/__fragment_#{nonce}_(\w+?)__/) { fragments.fetch(Regexp.last_match(1).to_sym) }
  end
end
