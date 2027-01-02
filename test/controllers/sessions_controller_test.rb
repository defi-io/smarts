require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_session_path
    assert_response :success
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "the session keeps the visitor's address: CF-Connecting-IP only behind Cloudflare" do
    { "172.70.1.1" => "203.0.113.7", "198.51.100.9" => "198.51.100.9" }.each do |peer, expected|
      post session_path, params: { email_address: @user.email_address, password: "password" },
                         headers: { "X-Forwarded-For" => peer, "CF-Connecting-IP" => "203.0.113.7" }

      assert_equal expected, Session.order(:id).last.ip_address
    end
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
  end

  test "destroy" do
    sign_in_as(User.take)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end
end
