require "application_system_test_case"

class ThemeSwitcherTest < ApplicationSystemTestCase
  LIGHT = "light".freeze
  DARK  = "dark".freeze

  teardown { emulate_system_theme(LIGHT) }

  test "follows the system until a theme is picked, and remembers the pick" do
    emulate_system_theme(DARK)
    visit "/chains"
    assert_equal DARK, rendered_theme

    pick "Light"
    assert_equal LIGHT, rendered_theme

    visit "/articles"
    assert_equal LIGHT, rendered_theme
    click_button "Theme"
    assert_selector "button[aria-pressed='true']", text: "Light"
    click_button "Light"

    pick "System"
    assert_equal DARK, rendered_theme
    visit "/chains"
    assert_equal DARK, rendered_theme
  end

  test "a saved dark theme overrides a light system" do
    emulate_system_theme(LIGHT)
    visit "/chains"
    pick "Dark"
    page.refresh

    assert_equal DARK, rendered_theme
  end

  test "the menu closes on escape and on an outside click" do
    visit "/chains"

    click_button "Theme"
    assert_button "Dark"
    find("body").send_keys(:escape)
    assert_no_button "Dark"

    click_button "Theme"
    assert_button "Dark"
    find("h1").click
    assert_no_button "Dark"
  end

  private

  def pick(name)
    click_button "Theme"
    click_button name
    assert_no_button name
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
