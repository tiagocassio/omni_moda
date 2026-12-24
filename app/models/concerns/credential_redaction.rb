# frozen_string_literal: true

# Keeps provider credentials out of logs and exception payloads that call inspect.
module CredentialRedaction
  SENSITIVE_ATTRIBUTE = /(token|secret|password|api_key|ciphertext|private_key|client_id|credential|payment_settings)/i

  def inspect
    safe_attributes = attributes.filter_map do |key, value|
      next if key.match?(SENSITIVE_ATTRIBUTE)

      "#{key}=#{value.inspect}"
    end
    "#<#{self.class.name} #{safe_attributes.join(", ")}>"
  end
end
