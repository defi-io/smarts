require "test_helper"

class SignupClosedTest < ActionDispatch::IntegrationTest
  test "public signup is closed" do
    get "/users/new"
    assert_response :not_found

    assert_no_difference "User.count" do
      post "/users", params: { user: { name: "X", email_address: "x@example.com", password: "password", password_confirmation: "password" } }
      assert_response :not_found
    end
  end
end
