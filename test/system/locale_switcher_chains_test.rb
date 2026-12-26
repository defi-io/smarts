require "application_system_test_case"

class LocaleSwitcherChainsTest < ApplicationSystemTestCase
  test "switching locale on the chains page keeps the chains route localized" do
    visit "/chains"

    assert_text "Supported chains"

    click_button "EN"
    click_button "简体中文"

    assert_current_path "/cn/chains", ignore_query: true
    assert_text "支持的链"
  end

  test "switching locale on the connect page keeps the connect route localized" do
    visit "/connect"

    click_button "EN"
    click_button "简体中文"
    assert_current_path "/cn/connect", ignore_query: true
    assert_text "问你的 AI"

    click_button "简"
    click_button "English"
    assert_current_path "/connect", ignore_query: true
    assert_text "Ask your AI"
  end
end
