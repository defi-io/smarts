require "test_helper"

class MarketingControllerTest < ActionDispatch::IntegrationTest
  setup do
    Chains::Seeder.call
  end

  test "home renders successfully with the hero" do
    get root_path
    assert_response :success
    assert_match "smarts.md", response.body
    assert_match "Live docs for every smart contract.", response.body
  end

  test "home hides nav links but shows the locale switcher" do
    get root_path
    assert_response :success

    refute_match ">Articles<", response.body.split("</nav>").first
    refute_match ">My<", response.body
    assert_match ">EN<", response.body
  end

  # Prevents the mobile-overflow regression fixed in fix/mobile-layout: flex
  # items with unbreakable descendants (long hex addresses, <pre> source
  # blocks) can expand past the viewport on narrow screens. overflow-x-hidden
  # on <body> is the safety net. Applies to the shared layout so every page
  # inherits the same protection.
  test "body carries overflow-x-hidden so mobile never horizontal-scrolls the page" do
    get root_path
    assert_response :success
    assert_match %r{<body[^>]*class="[^"]*overflow-x-hidden}, response.body
  end

  test "home links to the connect page" do
    get root_path
    assert_response :success
    assert_match %r{<a href="/connect"[^>]*>connect your AI agent</a>}, response.body
  end

  test "home loads the live figures in a lazy frame" do
    get "/cn"
    assert_match %r{<turbo-frame id="live_board" src="/cn/live-board"}, response.body
  end

  test "live board renders each figure and links to its contract" do
    tile = Marketing::LiveBoard::Tile
    tiles = [
      tile.new(slug: "usdc-eth", title: "USDC", metric: :market_cap, value: 46_174_521_086.0, detail: 0.9998),
      tile.new(slug: "aavev3-pool-eth", title: "Aave V3", metric: :supplied, value: 18.5e9, detail: 7.49e9),
      tile.new(slug: "univ3-usdc-weth-eth", title: "WETH / USDC", metric: :spot_price, value: 3012.456, detail: nil)
    ]
    stub_class_method(Marketing::LiveBoard, :call, -> { tiles }) { get "/cn/live-board" }

    assert_response :success
    assert_match '<turbo-frame id="live_board"', response.body
    assert_match %r{href="/cn/usdc-eth"}, response.body
    assert_match "$46.2B", response.body
    assert_match "价格 $0.9998", response.body
    assert_match "已借出 $7.49B", response.body
    assert_match "$3,012.46", response.body
    refute_match(/translation missing/i, response.body)
  end

  test "live board is an empty frame when nothing could be read" do
    stub_class_method(Marketing::LiveBoard, :call, -> { [] }) { get "/live-board" }
    assert_response :success
    refute_match "<a ", response.body
  end

  test "home surfaces a chains entry button" do
    get root_path

    assert_response :success
    assert_match %r{<a href="/chains"[^>]*>.*?Browse chains.*?</a>}m, response.body
  end

  test "chains index renders the catalog" do
    get "/chains"

    assert_response :success
    assert_match "Supported chains", response.body
    assert_match "Ethereum", response.body
    refute_match "Linea", response.body
    refute_match "Sepolia", response.body
  end

  test "chains index filters by search term" do
    get "/chains", params: { q: "PancakeSwap" }

    assert_response :success
    assert_match "BNB Smart Chain", response.body
    refute_match "Ethereum", response.body
    refute_match "Linea", response.body
  end

  test "retired chains and testnets redirect to the chain directory" do
    address = "0x#{'a' * 40}"
    {
      "/testnets" => "/chains",
      "/cn/testnets" => "/cn/chains",
      "/chains/linea" => "/chains",
      "/tw/chains/monad-testnet.md" => "/tw/chains",
      "/linea/#{address}" => "/chains",
      "/cn/blast/#{address}.md" => "/cn/chains",
      "/opbnb/#{address}/live" => "/chains"
    }.each do |from, to|
      get from
      assert_response :moved_permanently, from
      assert_equal "http://www.example.com#{to}", response.location, from
    end
  end

  test "unknown chains are still a 404" do
    get "/chains/solana"
    assert_response :not_found
  end

  test "articles are linked from the footer, not the main navigation" do
    get "/chains"

    nav, rest = response.body.split("</nav>", 2)
    refute_match %r{href="/articles"}, nav
    assert_match %r{href="/articles"}, rest[/<footer.*/m]
  end

  test "chain detail renders the contract catalog" do
    get "/chains/eth"

    assert_response :success
    assert_match "Ethereum", response.body
    assert_match "USD Coin", response.body
    assert_match "Wrapped Ether", response.body
    assert_match "/chains/eth.md", response.body
  end

  test "chain pages without contracts omit the contracts heading" do
    Contract.joins(:chain).where(chains: { slug: "robinhood" }).update_all(catalog_kind: nil)
    get "/chains/robinhood"

    assert_response :success
    refute_match(/>Contracts<\/h2>/, response.body)
  end

  test "chain markdown renders an AI-friendly summary" do
    get "/chains/eth.md"

    assert_response :success
    assert_equal "text/markdown", response.media_type
    assert_match "# Ethereum", response.body
    assert_match "## Query via AI agent", response.body
    assert_match "## Contracts", response.body
  end

  test "localized chain markdown routes work" do
    get "/cn/chains/eth.md"

    assert_response :success
    assert_equal "text/markdown", response.media_type
    assert_match "# Ethereum", response.body
  end

  test "localized chains URLs render the localized catalog" do
    get "/cn/chains"

    assert_response :success
    assert_match "支持的链", response.body
    assert_match %r{href="/cn/chains/eth"}, response.body
  end

  test "polymarket page uses natural-language AI prompts, not tool call syntax" do
    market = PolymarketClient::Market.new(
      condition_id: "0x" + ("12" * 32),
      slug: "will-example-happen",
      question: "Will example happen?",
      outcomes: [ "Yes", "No" ],
      clob_token_ids: [ "101", "202" ],
      tokens: [
        PolymarketClient::Token.new(outcome: "Yes", token_id: "101", price: BigDecimal("0.6")),
        PolymarketClient::Token.new(outcome: "No", token_id: "202", price: BigDecimal("0.4"))
      ],
      active: true,
      closed: false,
      neg_risk: false,
      volume_num: BigDecimal("1000")
    )

    stub_class_method(PolymarketClient, :fetch_top_markets, ->(limit:) { [ market ] }) do
      stub_class_method(PolymarketClient, :fetch_live_prices, ->(_token_ids) { {} }) do
        get "/polymarket"
      end
    end

    assert_response :success
    assert_match "Ask Your AI", response.body
    assert_match "Audit how this market resolved on-chain", response.body
    refute_match(/get_polymarket_\w+\(/, response.body)
    refute_match(/read_contract_state\(/, response.body)
    refute_match(/get_governance_timeline\(/, response.body)
  end

  # Declares the homepage search form to Google so the sitelinks searchbox
  # becomes eligible on brand queries. If this JSON-LD is lost, the searchbox
  # quietly stops appearing — no error, just missing SERP surface area.
  # Guards the default OG card. If someone deletes the PNG (or the SVG build
  # step goes out of sync), every social share silently loses its card. Path
  # is derived from the helper constant so renaming one without the other
  # fails the test — no silent orphan file.
  test "og-default.png asset is served at the URL the SEO helper advertises" do
    path = URI.parse(SeoHelper::DEFAULT_OG_IMAGE).path
    get path

    assert_response :success
    assert_equal "image/png", response.media_type
    # PNG magic header: 8 bytes starting with 89 50 4E 47 (‰PNG)
    assert_equal "\x89PNG".b, response.body.byteslice(0, 4)
  end

  test "home emits WebSite + SearchAction JSON-LD so Google's sitelinks searchbox is eligible" do
    get root_path
    assert_response :success

    website = response.body.scan(%r{<script type="application/ld\+json">(.+?)</script>}m)
                           .map { |m| JSON.parse(m[0]) }
                           .find { |j| j["@type"] == "WebSite" }

    assert website, "expected a WebSite JSON-LD on the home page"
    assert_equal "SearchAction", website["potentialAction"]["@type"]
    assert_match(/\{search_term_string\}/, website["potentialAction"]["target"]["urlTemplate"])
  end

  test "home emits an ItemList JSON-LD for the top curated contract URLs" do
    get root_path
    assert_response :success

    item_list = response.body.scan(%r{<script type="application/ld\+json">(.+?)</script>}m)
                            .map { |m| JSON.parse(m[0]) }
                            .find { |j| j["@type"] == "ItemList" }

    assert item_list, "expected an ItemList JSON-LD on the home page"
    assert_equal 50, item_list["numberOfItems"]
    assert_equal "https://smarts.md/usdc-eth", item_list["itemListElement"].first["item"]
  end

  test "home localizes featured contract URLs and JSON-LD when the locale cookie is set" do
    Article.create!(
      slug: "1c",
      user: users(:one),
      category: "company",
      subcategory: "updates",
      title: { "en" => "English update", "zh-CN" => "中文更新" },
      summary: { "en" => "English summary", "zh-CN" => "中文摘要" },
      content: { "en" => "English body", "zh-CN" => "中文正文" },
      published_at: Time.current
    )

    cookies[:locale] = "cn"
    get root_path

    assert_response :success
    assert_match %r{href="/cn/usdc-eth"[^>]*>.*?<span class="block">USD Coin</span>}m, response.body
    assert_match %r{href="/cn/articles"[^>]*>浏览所有文章</a>}, response.body
    assert_match "Circle 发行的受监管美元稳定币，流动性深厚。", response.body
    refute_match "Circle's regulated USD stablecoin", response.body
    refute_match "largest by market cap", response.body
    refute_match "按市值计规模最大", response.body

    item_list = response.body.scan(%r{<script type="application/ld\+json">(.+?)</script>}m)
                            .map { |m| JSON.parse(m[0]) }
                            .find { |j| j["@type"] == "ItemList" }

    assert item_list, "expected an ItemList JSON-LD on the home page"
    assert_equal "https://smarts.md/cn/usdc-eth", item_list["itemListElement"].first["item"]
  end

  test "home renders the curated featured section" do
    get root_path
    assert_response :success

    # Section header
    assert_match "Start from a curated blue chip", response.body

    # All four category headers
    %w[Stablecoins Governance Multi-chain].each do |heading|
      assert_match heading, response.body, "expected category heading #{heading.inspect}"
    end
    assert_match "DEX", response.body # matches "DEX & Wrapped"
    assert_match "BNB Smart Chain", response.body

    # Spot-check a few featured items render as clickable links. Items with
    # a slug link via `/{slug}`, items without link via `/{chain}/{address}`.
    MarketingController::FEATURED.sample(3).each do |item|
      slug = ContractSlugResolver.for(item[:chain], item[:address])
      expected_href = slug ? "/#{slug}" : "/#{item[:chain]}/#{item[:address]}"
      assert_match expected_href, response.body,
                   "expected link to #{expected_href} on home page"
    end
  end

  test "home featured cards show ticker titles with human-readable subtitles" do
    get root_path
    assert_response :success

    {
      "usdc-eth" => "USD Coin",
      "usdt-eth" => "Tether USD",
      "dai-eth" => "Dai",
      "uni-eth" => "Uniswap",
      "link-eth" => "Chainlink",
      "aave-eth" => "Aave",
      "usdc-base" => "USD Coin (Base)",
      "usdc-arbitrum" => "USD Coin (Arbitrum)",
      "usdt-bnb" => "Tether USD (BNB)",
      "wbnb-bnb" => "Wrapped BNB",
      "cake-bnb" => "PancakeSwap",
      "wpol-polygon" => "Wrapped POL"
    }.each do |slug, subtitle|
      assert_match %r{href="/#{slug}"[^>]*>.*?<span class="block">#{Regexp.escape(subtitle)}</span>}m,
                   response.body
    end
  end

  test "sitemap.xml exposes every canonical contract URL" do
    Article.create!(
      slug: "1z",
      user: users(:one),
      category: "company",
      subcategory: "updates",
      title: { "en" => "Sitemap article", "zh-CN" => "站点地图文章" },
      summary: { "en" => "Summary", "zh-CN" => "摘要" },
      content: { "en" => "English body", "zh-CN" => "中文正文" },
      published_at: 1.day.ago
    )

    get "/sitemap.xml"

    assert_response :success
    assert_equal "application/xml", response.media_type

    urls = response.body.scan(%r{<loc>([^<]+)</loc>}).flatten
    expected_length = ContractSlugResolver.canonical_slugs.length + Article.published.first.available_locales.length + 1 + Chain.for_display.length + 3 # /connect in three locales
    assert_equal expected_length, urls.length
    assert_equal "https://smarts.md/usdc-eth", urls.first
    assert_includes urls, "https://smarts.md/wpol-polygon"
    refute_includes urls, "https://smarts.md/wmatic-polygon"
    assert_includes urls, "https://smarts.md/1z"
    assert_includes urls, "https://smarts.md/cn/1z"
    assert_includes urls, "https://smarts.md/chains"
    assert_includes urls, "https://smarts.md/chains/eth"
  end

  test "llms.txt lists every MCP tool" do
    text = Rails.public_path.join("llms.txt").read
    MarketingController::MCP_TOOLS.each { |tool| assert_includes text, "`#{tool[:name]}`" }
    assert_includes text, "#{MarketingController::MCP_TOOLS.size} tools"
  end

  test "robots.txt advertises the sitemap" do
    get "/robots.txt"

    assert_response :success
    assert_match %r{^Sitemap: https://smarts\.md/sitemap\.xml$}, response.body
  end

  test "IndexNow key file is served at the site root" do
    key = "76c5b9a298707d207cb8f424f42b2aff"
    get "/#{key}.txt"

    assert_response :success
    assert_equal key, response.body.strip
  end

  test "home redirects q= input with chain/address pattern to the canonical contract URL" do
    get root_path, params: { q: "eth/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48" }
    assert_redirected_to "/usdc-eth"
  end

  test "home redirects q= input to the localized canonical contract URL when a locale cookie is set" do
    cookies[:locale] = "cn"
    get root_path, params: { q: "eth/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48" }
    assert_redirected_to "/cn/usdc-eth"
  end

  # Structural guards on the FEATURED constant — catches typos, wrong chain
  # slugs, malformed addresses before they hit production.

  test "every FEATURED entry has a supported chain slug" do
    supported = Chain::DISPLAY_ORDER
    MarketingController::FEATURED.each do |item|
      assert_includes supported, item[:chain],
                      "FEATURED entry #{item[:symbol]} uses unsupported chain #{item[:chain].inspect}"
    end
  end

  test "every FEATURED address is lowercase 0x + 40 hex" do
    MarketingController::FEATURED.each do |item|
      assert_match(/\A0x[0-9a-f]{40}\z/, item[:address],
                   "malformed address for #{item[:symbol]}: #{item[:address]}")
    end
  end

  test "no duplicate (chain, address) pairs in FEATURED" do
    pairs = MarketingController::FEATURED.map { |i| [ i[:chain], i[:address] ] }
    assert_equal pairs.length, pairs.uniq.length, "duplicate featured contract"
  end

  test "every FEATURED entry has all required keys populated" do
    required = %i[category chain address symbol name blurb]
    MarketingController::FEATURED.each do |item|
      required.each do |key|
        assert item[key].to_s.strip.present?,
               "FEATURED entry #{item[:symbol] || item[:address]} is missing #{key}"
      end
    end
  end

  test "every FEATURED chain has a display label in Chain.labels" do
    featured_chains = MarketingController::FEATURED.map { |i| i[:chain] }.uniq
    missing = featured_chains - Chain.labels.keys
    assert_empty missing, "chains in FEATURED but not in Chain.labels: #{missing.inspect}"
  end

  test "every distinct FEATURED category renders as a heading on the page" do
    get root_path
    assert_response :success

    categories = MarketingController::FEATURED.map { |i| i[:category] }.uniq
    categories.each do |cat|
      # Rails HTML-escapes category names (e.g. "DEX & Wrapped" → "DEX &amp; Wrapped")
      expected = CGI.escapeHTML(cat)
      assert_match expected, response.body,
                   "expected category heading #{cat.inspect} on home page"
    end
  end

  test "home does NOT redirect on malformed q= values" do
    [ "hello", "eth/notahex", "eth/0x123", "/../etc/passwd" ].each do |bad|
      get root_path, params: { q: bad }
      assert_response :success, "should render home, not redirect, for q=#{bad.inspect}"
    end
  end

  # ---------- /connect page (MCP setup) ----------

  test "connect page renders at /connect" do
    get "/connect"

    assert_response :success
    assert_match "Point your AI at smarts.md", response.body
    assert_match "https://smarts.md/mcp", response.body
    assert_match %r{href="/chains"[^>]*>\s*Browse chains\s*</a>}m, response.body
    assert_match "Quick install", response.body
    assert_match "claude mcp add", response.body
    assert_match "Ask your AI", response.body
    assert_match "Tools", response.body
    assert_match %r{href="/chains"[^>]*>Browse chains</a>}, response.body
  end

  # The page once hardcoded a dark background under theme-aware text, which made
  # most of it unreadable in light mode, and covered the site nav with an overlay.
  test "connect page uses theme colors only and keeps the site nav" do
    [ "/connect", "/cn/connect", "/tw/connect" ].each do |path|
      get path

      assert_response :success
      assert_no_match(/bg-neutral|text-neutral-content|text-white|text-gray-|fixed inset-0/, response.body)
      assert_select "nav a[href='/']", text: "smarts.md"
      assert_select "nav [data-controller='locale-switcher']"
    end
  end

  test "connect page translates every tool, example query and shortcut" do
    entries = MarketingController::MCP_TOOLS.map { |tool| [ "tool_blurbs.#{tool[:name]}", tool[:blurb] ] } +
      MarketingController::MCP_EXAMPLE_QUERIES.map { |ex| [ "example_queries.#{ex.fetch(:key)}", ex[:q] ] } +
      MarketingController::MCP_SHORTCUTS.map { |shortcut| [ "shortcut_blurbs.#{shortcut[:slug].tr("-", "_")}", shortcut[:blurb] ] }
    assert_equal entries.size, entries.map(&:first).uniq.size, "translation keys must be unique"

    get "/connect"
    page_text = css_select("main").text
    entries.each { |_key, english| assert_includes page_text, english }

    { "/cn/connect" => "zh-CN", "/tw/connect" => "zh-TW" }.each do |path, locale|
      get path
      page_text = css_select("main").text

      entries.each do |key, english|
        full_key = "marketing.mcp.#{key}"
        assert I18n.exists?(full_key, locale, fallback: false), "missing #{locale} translation: #{full_key}"
        assert_includes page_text, I18n.t(full_key, locale: locale)
        assert_not_includes page_text, english
      end
    end
  end

  test "theme switcher is translated and the saved theme applies before the stylesheets" do
    { "/" => %w[System Light Dark], "/cn" => %w[跟随系统 浅色 深色], "/tw" => %w[跟隨系統 淺色 深色] }.each do |path, labels|
      get path

      assert_equal labels, css_select("nav [data-theme-choice]").map { |option| option.text.strip }
      assert_equal %w[system light dark], css_select("nav [data-theme-choice]").map { |option| option["data-theme-choice"] }
      assert_operator response.body.index("dataset.theme"), :<, response.body.index('rel="stylesheet"')
      assert_select "html[data-theme]", false, "pages are publicly cached, so the server must not render a theme"
    end
  end

  test "connect page is served in Chinese under a locale prefix" do
    get "/cn/connect"
    assert_select "html[lang='zh-CN']"
    assert_select "h1", text: I18n.t("marketing.mcp.heading", locale: "zh-CN")

    get "/tw/connect"
    assert_select "html[lang='zh-TW']"
    assert_select "h1", text: I18n.t("marketing.mcp.heading", locale: "zh-TW")
  end

  test "connect page JSON client snippets are valid and point at the endpoint" do
    get "/connect"

    configs = css_select("pre code").map(&:text).select { |text| text.start_with?("{") }.map { |text| JSON.parse(text) }
    assert_equal [
      { "url" => "https://smarts.md/mcp" },
      { "command" => "npx", "args" => [ "-y", "mcp-remote", "https://smarts.md/mcp" ] }
    ], configs.map { |config| config.dig("mcpServers", "smarts") }
  end

  # Guards the seo_meta migration from content_for :title. If someone reverts
  # connect.html.erb to the old `content_for :title, "..."` form, the layout
  # will silently fall back to the site-wide default title (since the layout
  # now reads :page_title, not :title).
  test "connect page emits its own title and description via seo_meta" do
    get "/connect"

    assert_match %r{<title>Connect your AI \| smarts.md</title>}, response.body
    assert_match %r{<meta property="og:title" content="Connect your AI \| smarts.md">}, response.body
    assert_match %r{<meta name="description" content="One MCP endpoint[^"]+Claude Code[^"]+">}, response.body
  end

  test "connect page lists every MCP tool exposed by the app" do
    get "/connect"

    MarketingController::MCP_TOOLS.each do |tool|
      assert_match tool[:name], response.body, "expected tool #{tool[:name]} on connect page"
    end
  end

  test "connect page explains on-chain native Polymarket verification without tool mapping snippets" do
    get "/connect"

    assert_response :success
    assert_match "On-chain native", response.body
    assert_match "Audit how a Polymarket market resolved on-chain", response.body
    assert_match "final payout vector", response.body
    refute_match(/read_contract_state\(/, response.body)
    refute_match(/get_polymarket_resolution\(/, response.body)
  end

  test "smarts.md root still renders the marketing home (not connect page)" do
    host! "smarts.md"
    get "/"

    assert_response :success
    assert_match "Live docs for every smart contract.", response.body
    refute_match "Point your AI at smarts.md", response.body,
                 "main domain must not leak the connect page hero"
  end

  test "connect page exposes all the public tools defined in app/tools/" do
    app_tool_names = Dir.glob(Rails.root.join("app/tools/*_tool.rb"))
                        .reject { |p| p.include?("application_tool") || p.include?("article") }
                        .map { |p| File.basename(p, "_tool.rb") }

    documented = MarketingController::MCP_TOOLS.map { |t| t[:name] }
    missing = app_tool_names - documented
    assert_empty missing, "tools present in app/tools but not on connect page: #{missing.inspect}"
  end

  # Catches example-query → tool-name drift. If someone renames a tool in
  # MCP_TOOLS but forgets to update the example, the page would point to a
  # phantom tool. Structural guard, not runtime check.
  test "every MCP_EXAMPLE_QUERIES entry references a known tool" do
    known_tools = MarketingController::MCP_TOOLS.map { |t| t[:name] }
    MarketingController::MCP_EXAMPLE_QUERIES.each do |ex|
      assert_includes known_tools, ex[:tool],
                      "example query #{ex[:q].inspect} references unknown tool #{ex[:tool].inspect}"
    end
  end

  test "connect page has a self canonical and hreflang for every locale" do
    { "/connect" => "en", "/cn/connect" => "zh-CN", "/tw/connect" => "zh-TW" }.each do |path, locale|
      get path

      assert_select "html[lang='#{locale}']"
      assert_select "link[rel=canonical][href='https://smarts.md#{path}']", 1
      assert_equal(
        { "en" => "https://smarts.md/connect", "zh-CN" => "https://smarts.md/cn/connect",
          "zh-TW" => "https://smarts.md/tw/connect", "x-default" => "https://smarts.md/connect" },
        css_select("link[rel=alternate][hreflang]").to_h { |link| [ link["hreflang"], link["href"] ] }
      )
      assert_select "nav a[href='#{path}']", text: "MCP"
    end
  end

  test "old MCP subdomain pages redirect permanently to connect" do
    host! "mcp.smarts.md"
    https!
    { "/" => "/connect", "/cn" => "/cn/connect", "/tw" => "/tw/connect" }.each do |old, new|
      get old

      assert_response :moved_permanently
      assert_equal "https://smarts.md#{new}", response.location
    end
  end

  test "other hosts keep the home page at their root" do
    [ "smarts.md", "random.smarts.md" ].each do |name|
      host! name
      get "/cn"

      assert_response :success
      assert_select "h1", text: I18n.t("marketing.home.badge", locale: "zh-CN")
    end
  end

  # Production-critical guard: the host-constrained root route MUST NOT
  # shadow the Streamable HTTP MCP transport mounted at /mcp. If it ever
  # does, AI clients hitting mcp.smarts.md/mcp would get the marketing
  # HTML page instead of an MCP JSON-RPC response, and nobody would know
  # until agents silently fail to initialize.
  #
  # The transport accepts POST (JSON-RPC requests), GET (optional SSE
  # stream), and DELETE (session termination). We POST an `initialize`
  # to prove the mount is live and the route ordering is correct.
  test "MCP transport still serves /mcp on the mcp.smarts.md host (not shadowed by marketing)" do
    host! "mcp.smarts.md"
    payload = {
      jsonrpc: "2.0",
      id: 1,
      method: "initialize",
      params: {
        protocolVersion: "2025-03-26",
        capabilities: {},
        clientInfo: { name: "rails-test", version: "0" }
      }
    }.to_json

    post "/mcp", params: payload,
                 headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" }

    refute_match "Point your AI at smarts.md", response.body,
                 "the MCP endpoint path must not render the marketing docs page"
    assert_match(/jsonrpc/, response.body,
                 "MCP transport should respond with JSON-RPC, proving it's still mounted ahead of the marketing route")
  end

  # ---------- .well-known/mcp.json manifest ----------

  test "well-known MCP manifest returns a JSON payload with top-level fields" do
    get "/.well-known/mcp.json"

    assert_response :success
    assert_equal "application/json; charset=utf-8", response.media_type + "; charset=#{response.charset}"

    body = JSON.parse(response.body)
    assert_equal "smarts", body["name"]
    assert body["version"].present?
    assert body["description"].present?
    assert_equal "https://smarts.md/", body["homepage_url"]
    assert_equal "https://smarts.md/connect", body["documentation_url"]
  end

  test "well-known MCP manifest advertises the Streamable HTTP transport with the canonical endpoint" do
    get "/.well-known/mcp.json"
    body = JSON.parse(response.body)

    streamable = body["transports"].find { |t| t["type"] == "streamable-http" }
    assert streamable, "expected a transport of type streamable-http"
    assert_equal "https://smarts.md/mcp", streamable["endpoint"]

    assert_equal "2025-03-26", body["protocol_version"]
  end

  test "well-known MCP manifest lists every MCP tool with its description" do
    get "/.well-known/mcp.json"
    body = JSON.parse(response.body)

    listed_names = body["tools"].map { |t| t["name"] }
    expected     = MarketingController::MCP_TOOLS.map { |t| t[:name] }
    assert_equal expected.sort, listed_names.sort

    body["tools"].each do |t|
      assert t["description"].present?, "tool #{t['name']} should include a description"
    end
  end

  test "well-known MCP manifest sends permissive CORS and short cache headers" do
    get "/.well-known/mcp.json"

    assert_equal "*", response.headers["Access-Control-Allow-Origin"]
    assert_match(/public/, response.headers["Cache-Control"])
    assert_match(/max-age=\d+/, response.headers["Cache-Control"])
  end

  test "well-known MCP manifest is served on the mcp.smarts.md host too" do
    host! "mcp.smarts.md"
    get "/.well-known/mcp.json"
    assert_response :success
    assert_equal "smarts", JSON.parse(response.body)["name"]
  end

  test "public descriptions no longer advertise the removed governance timeline" do
    get "/.well-known/ai-plugin.json"
    assert_response :success
    refute_match(/governance/i, response.body)

    get "/api/openapi.json"
    assert_response :success
    refute_match(/governance/i, JSON.parse(response.body).dig("info", "description"))

    get "/chains/eth.md"
    assert_response :success
    assert_match "recent activity, and admin controls", response.body
  end

  test "Aave V3 market tool is advertised in discovery and the openapi spec" do
    get "/.well-known/ai-plugin.json"
    assert_match "Aave V3 lending markets", JSON.parse(response.body)["description_for_model"]

    get "/api/openapi.json"
    assert JSON.parse(response.body)["paths"].keys.any? { |path| path.include?("get_aave_v3_market") }

    assert_includes MarketingController::MCP_EXAMPLE_QUERIES.map { |q| q[:tool] }, "get_aave_v3_market"
  end

  test "DefiLlama dataset tools are advertised in discovery" do
    get "/.well-known/ai-plugin.json"
    assert_match "DefiLlama stablecoin supply, protocol TVL and yield pools", JSON.parse(response.body)["description_for_model"]

    examples = MarketingController::MCP_EXAMPLE_QUERIES.map { |q| q[:tool] }
    assert_includes examples, "get_stablecoin_supply"
    assert_includes examples, "get_yield_pools"
  end

  test "Uniswap V3 quote tools are advertised in discovery" do
    get "/.well-known/ai-plugin.json"
    assert_match "pool discovery and swap quotes", JSON.parse(response.body)["description_for_model"]
    assert_includes MarketingController::MCP_EXAMPLE_QUERIES.map { |q| q[:tool] }, "quote_uniswap_v3_swap"
  end
end
