require "application_system_test_case"

class ProjectSettingsTest < ApplicationSystemTestCase
  test "click cog opens drawer, fill and save persists to DB" do
    visit root_url

    # Drawer hidden initially
    assert_no_selector "h2", text: "Settings"

    # Click cog to open drawer
    find("button[aria-label='Settings']").click
    assert_selector "h2", text: "Settings"

    # Fill in form
    fill_in "Project Name", with: "My Dashboard"
    fill_in "Repository Path", with: "/work/gregs-project-dashboard"
    fill_in "Tmux Socket Path", with: "/tmp/nix-flake-tmux/default"

    # Save submits form and redirects to root
    click_button "Save Settings"

    # Should be back on dashboard (wait for page to fully load after redirect)
    assert_text "Work items will appear here"

    # Verify DB was updated
    project = Project.first
    assert_equal "My Dashboard", project.name
    assert_equal "/work/gregs-project-dashboard", project.path
    assert_equal "/tmp/nix-flake-tmux/default", project.tmux_socket_path

    # Revisit page and reopen drawer to verify values persisted in form
    visit root_url
    find("button[aria-label='Settings']").click
    assert_field "Project Name", with: "My Dashboard"
    assert_field "Repository Path", with: "/work/gregs-project-dashboard"
    assert_field "Tmux Socket Path", with: "/tmp/nix-flake-tmux/default"
  end
end
