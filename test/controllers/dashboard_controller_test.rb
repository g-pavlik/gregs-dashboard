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
end
