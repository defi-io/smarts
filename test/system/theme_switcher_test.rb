require "application_system_test_case"

class ThemeSwitcherTest < ApplicationSystemTestCase
  LIGHT = "light".freeze
  DARK  = "dark".freeze

  teardown { emulate_system_theme(LIGHT) }

  test "follows the system until the first click, then switches with each click" do
    emulate_system_theme(DARK)
    visit "/chains"
    assert_equal DARK, rendered_theme

    switch_theme
    assert_equal LIGHT, rendered_theme

    visit "/articles"
    assert_equal LIGHT, rendered_theme

    switch_theme
    assert_equal DARK, rendered_theme
  end

  test "a saved dark theme overrides a light system" do
    emulate_system_theme(LIGHT)
    visit "/chains"
    switch_theme
    page.refresh

    assert_equal DARK, rendered_theme
  end

  private

  def switch_theme
    click_button "Switch between light and dark"
  end

  # daisyUI sets color-scheme with each theme, so this is what is really painted.
  def rendered_theme
    evaluate_script("getComputedStyle(document.documentElement).colorScheme")
  end

  def emulate_system_theme(theme)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
      features: [ { name: "prefers-color-scheme", value: theme } ])
  end
end
