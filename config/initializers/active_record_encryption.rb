# Active Record Encryption requires three keys in production (set them as ENV
# variables or credentials). Development and test fall back to deterministic
# local keys so a fresh checkout works without extra setup.
if Rails.env.local? && ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"].blank?
  Rails.application.config.active_record.encryption.primary_key = "6f25bfaa5fcac64636ab928df871ae1c5d7b0e37f9402ae0d74daa05b09edbbc"
  Rails.application.config.active_record.encryption.deterministic_key = "f3b12a221feaf205215f8a4d14380d2c04e9adfd3cc9f67879dc091183028453"
  Rails.application.config.active_record.encryption.key_derivation_salt = "c6a4d1795bcbeb0ba45c75ca1445e5633c9385b4a44779a3453ce7d4349d7d33"
end
