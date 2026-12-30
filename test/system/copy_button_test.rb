require "application_system_test_case"

class CopyButtonTest < ApplicationSystemTestCase
  test "copy button confirms in the page language and then resets" do
    { "/connect" => %w[Copy Copied], "/cn/connect" => %w[复制 已复制], "/tw/connect" => %w[複製 已複製] }.each do |path, (label, copied)|
      visit path
      execute_script("Object.defineProperty(navigator, 'clipboard', { value: { writeText: async () => {} } })")
      button = first("[data-controller='copy']")
      assert_equal label, button.text

      2.times { button.click }
      assert_selector "[data-controller='copy']", text: copied, exact_text: true
      assert_selector "[data-controller='copy'] svg", count: 1
      save_screenshot(ENV["COPY_SHOT"]) if ENV["COPY_SHOT"] && path == "/cn/connect"
      assert_no_selector "[data-controller='copy']", text: copied, exact_text: true, wait: 4
      assert_equal label, button.text
    end
  end
end
