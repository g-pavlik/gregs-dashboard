require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "GET / returns 200" do
    get root_url
    assert_response :success
  end

  test "response contains dashboard heading" do
    get root_url
    assert_select "h1", "Dev Dashboard"
  end

  test "page includes ActionCable meta tag" do
    get root_url
    assert_select "meta[name='action-cable-url']"
  end

  test "page includes stimulus_reflex in importmap" do
    get root_url
    assert_match %r{stimulus_reflex}, response.body
  end
end
