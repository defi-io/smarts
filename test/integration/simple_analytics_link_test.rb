require "test_helper"

# Simple Analytics' free plan looks for this link and locks the dashboard without it.
class SimpleAnalyticsLinkTest < ActionDispatch::IntegrationTest
  test "pages show the Simple Analytics link" do
    host! "smarts.md"
    %w[/ /connect].each do |path|
      get path
      assert_response :success, path
      assert_select "a.sa-credit[href=?]", "https://www.simpleanalytics.com?utm_source=smarts.md&utm_content=badge", 1, path
    end
  end
end
