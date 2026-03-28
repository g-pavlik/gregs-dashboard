require "application_system_test_case"

class ProjectSettingsTest < ApplicationSystemTestCase
  test "click cog opens drawer then fill and save" do
    visit root_url

    # Click cog to open drawer
    click_button "Settings"
    assert_selector "h2", text: "Settings"

    # Fill in form
    fill_in "Project Name", with: "My Dashboard"
    fill_in "Repository Path", with: "/work/gregs-project-dashboard"
    fill_in "Tmux Socket Dir", with: "/tmp/nix-flake-tmux"
    fill_in "Main Branch", with: "main"

    # Save
    click_button "Save Settings"

    # Drawer should close
    assert_no_selector "h2", text: "Settings"

    # Reopen and verify values persisted
    click_button "Settings"
    assert_field "Project Name", with: "My Dashboard"
    assert_field "Repository Path", with: "/work/gregs-project-dashboard"
    assert_field "Tmux Socket Dir", with: "/tmp/nix-flake-tmux"
    assert_field "Main Branch", with: "main"
  end
end
