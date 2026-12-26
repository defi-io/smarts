require "test_helper"

class Marketing::SitemapBuilderTest < ActiveSupport::TestCase
  test "returns canonical contract, chain, and locale-specific article paths" do
    article = Article.create!(
      slug: "1z",
      user: users(:one),
      category: "company",
      subcategory: "updates",
      title: { "en" => "Sitemap article", "zh-CN" => "站点地图文章" },
      summary: { "en" => "Summary", "zh-CN" => "摘要" },
      content: { "en" => "English body", "zh-CN" => "中文正文" },
      published_at: 1.day.ago
    )

    Chains::Seeder.call
    result = Marketing::SitemapBuilder.call(contract_limit: 50)

    expected_length = 50 + article.available_locales.length + 1 + Chain.for_display.length
    assert_equal expected_length, result.entries.length
    assert_equal "https://smarts.md/usdc-eth", result.entries.first[:loc]
    urls = result.entries.map { |entry| entry[:loc] }
    assert_includes urls, "https://smarts.md/1z"
    assert_includes urls, "https://smarts.md/cn/1z"
    assert_includes urls, "https://smarts.md/chains"
    assert_includes urls, "https://smarts.md/chains/eth"
  end

  test "the 50 contract entries include both BUSD pages" do
    Chains::Seeder.call
    urls = Marketing::SitemapBuilder.call.entries.map { |entry| entry[:loc] }

    assert_includes urls, "https://smarts.md/busd-eth"
    assert_includes urls, "https://smarts.md/busd-bnb"
  end

  test "every entry has a lastmod taken from its own row" do
    Chains::Seeder.call
    contract = Contract.find_by!(catalog_slug: "usdc-eth")
    contract.update_columns(updated_at: Time.utc(2030, 1, 2))

    entries = Marketing::SitemapBuilder.call.entries
    assert_empty entries.reject { |entry| entry[:lastmod] }
    lastmods = entries.to_h { |entry| [ entry[:loc], entry[:lastmod] ] }
    %w[/usdc-eth /chains/eth /chains].each { |path| assert_equal Time.utc(2030, 1, 2), lastmods["https://smarts.md#{path}"], path }
    assert_operator lastmods["https://smarts.md/chains/base"], :<, Time.utc(2030, 1, 1)
  end
end
