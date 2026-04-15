require "cucumber/rails"
require "capybara/playwright"

OmniAuth.config.test_mode = true
silence_warnings { Object.const_set(:ALLOWED_GITHUB_USERS, (ALLOWED_GITHUB_USERS + ["testuser"]).freeze) } unless ALLOWED_GITHUB_USERS.include?("testuser")

DatabaseCleaner.strategy = :truncation

Capybara.register_driver :playwright do |app|
  Capybara::Playwright::Driver.new(app,
    browser_type: :chromium,
    headless: true,
    playwright_cli_executable_path: ENV.fetch("PLAYWRIGHT_CLI_EXECUTABLE_PATH", "playwright")
  )
end

Capybara.default_driver = :playwright
Capybara.javascript_driver = :playwright
Capybara.default_max_wait_time = 5
Capybara.disable_animation = true
