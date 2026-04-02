require "test_helper"
require "capybara/playwright"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :playwright, screen_size: [ 1400, 900 ], options: {
    headless: true,
    browser_type: :chromium,
    playwright_cli_executable_path: ENV.fetch("PLAYWRIGHT_CLI_EXECUTABLE_PATH", "playwright")
  }
end
