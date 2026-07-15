Rails.application.config.middleware.use OmniAuth::Builder do
  provider :github,
           Rails.application.credentials.dig(:github, :client_id) || "test",
           Rails.application.credentials.dig(:github, :client_secret) || "test",
           scope: "read:user"

  provider :gitlab,
           Rails.application.credentials.dig(:gitlab, :client_id) || "test",
           Rails.application.credentials.dig(:gitlab, :client_secret) || "test",
           scope: "read_user"
end

# Enable test mode in dev/test when no real credentials configured for either provider
if !Rails.env.production? && (Rails.application.credentials.dig(:github, :client_id).blank? || Rails.application.credentials.dig(:gitlab, :client_id).blank?)
  OmniAuth.config.test_mode = true
end
