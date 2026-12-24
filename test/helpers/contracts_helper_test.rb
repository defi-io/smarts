require "test_helper"
require "ostruct"

class ContractsHelperTest < ActionView::TestCase
  test "format_abi_value formats uint with thousands separators" do
    assert_equal "1,000,000", format_abi_value(1_000_000, "uint256")
    assert_equal "18", format_abi_value(18, "uint8")
    assert_equal "0", format_abi_value(0, "uint256")
  end

  test "format_abi_value formats int* same as uint" do
    assert_equal "-1,234,567", format_abi_value(-1_234_567, "int256")
  end

  test "format_abi_value renders bool" do
    assert_equal "true", format_abi_value(true, "bool")
    assert_equal "false", format_abi_value(false, "bool")
  end

  test "format_abi_value lowercases address" do
    assert_equal "0xdeadbeef", format_abi_value("0xDeAdBeEf", "address")
  end

  test "format_abi_value truncates long strings" do
    short = "hello"
    assert_equal "hello", format_abi_value(short, "string")

    long = "x" * 100
    formatted = format_abi_value(long, "string")
    assert formatted.end_with?("..."), "long strings should be truncated with ellipsis"
    assert formatted.length <= 80
  end

  test "format_abi_value converts bytes to hex" do
    bytes = [ 0xca, 0xfe, 0xba, 0xbe ].pack("C*")
    assert_equal "0xcafebabe", format_abi_value(bytes, "bytes32")
    assert_equal "0xcafebabe", format_abi_value(bytes, "bytes")
  end

  test "format_abi_value renders arrays inline" do
    assert_equal "[1, 2, 3]", format_abi_value([ 1, 2, 3 ], "uint256[]")
  end

  test "format_abi_value handles nested arrays" do
    assert_equal "[[1, 2], [3]]", format_abi_value([ [ 1, 2 ], [ 3 ] ], "uint256[][]")
  end

  test "format_abi_output renders tuple with component names inline" do
    tuple_value = [ 1_000_000_000, "0xabc", true ]
    output = {
      "type" => "tuple",
      "components" => [
        { "name" => "liquidity", "type" => "uint256" },
        { "name" => "addr",      "type" => "address" },
        { "name" => "unlocked",  "type" => "bool" }
      ]
    }

    assert_equal "(liquidity: 1,000,000,000, addr: 0xabc, unlocked: true)",
                 format_abi_output(tuple_value, output)
  end

  test "format_abi_output renders unnamed tuple components without labels" do
    output = {
      "type" => "tuple",
      "components" => [ { "type" => "uint256" }, { "type" => "uint256" } ]
    }
    assert_equal "(1,000, 2,000)", format_abi_output([ 1_000, 2_000 ], output)
  end

  test "format_abi_output handles arrays of tuples" do
    output = {
      "type" => "tuple[]",
      "components" => [
        { "name" => "a", "type" => "uint256" },
        { "name" => "b", "type" => "uint256" }
      ]
    }
    assert_equal "[(a: 1, b: 2), (a: 3, b: 4)]",
                 format_abi_output([ [ 1, 2 ], [ 3, 4 ] ], output)
  end

  test "format_abi_output passes through scalars to format_abi_value" do
    assert_equal "1,000,000", format_abi_output(1_000_000, { "type" => "uint256" })
    assert_equal "true", format_abi_output(true, { "type" => "bool" })
  end

  test "render_live_result formats tuple return value with component names" do
    result = ChainReader::Multicall3Client::Result.new(
      success: true,
      values: [ [ 7919111111111, -42, true ] ]
    )
    fn = {
      "outputs" => [ {
        "type" => "tuple",
        "components" => [
          { "name" => "sqrtPriceX96", "type" => "uint160" },
          { "name" => "tick",         "type" => "int24" },
          { "name" => "unlocked",     "type" => "bool" }
        ]
      } ]
    }

    html = render_live_result(result, fn)
    assert_includes html, "sqrtPriceX96: 7,919,111,111,111"
    assert_includes html, "tick: -42"
    assert_includes html, "unlocked: true"
  end

  test "render_live_result returns nil when result is nil" do
    assert_nil render_live_result(nil, { "outputs" => [ { "type" => "uint256" } ] })
  end

  test "render_live_result renders success value with arrow and success styling" do
    result = ChainReader::Multicall3Client::Result.new(success: true, values: [ 42 ])
    fn = { "outputs" => [ { "type" => "uint256" } ] }

    html = render_live_result(result, fn)
    assert_includes html, "→"
    assert_includes html, "42"
    assert_includes html, "text-success"
  end

  test "render_live_result renders 'reverted' badge on failure" do
    result = ChainReader::Multicall3Client::Result.new(success: false, error: "execution reverted")
    fn = { "outputs" => [ { "type" => "uint256" } ] }

    html = render_live_result(result, fn)
    assert_includes html, "reverted"
    assert_includes html, "text-error"
  end

  test "render_live_result returns nil when outputs list is empty" do
    result = ChainReader::Multicall3Client::Result.new(success: true, values: [])
    fn = { "outputs" => [] }

    assert_nil render_live_result(result, fn)
  end

  test "render_live_result joins multi-return values with commas" do
    result = ChainReader::Multicall3Client::Result.new(success: true, values: [ 1, 2 ])
    fn = { "outputs" => [ { "type" => "uint256" }, { "type" => "uint256" } ] }

    html = render_live_result(result, fn)
    assert_includes html, "1, 2"
  end

  test "function_signature_with_params renders zero-arg as bare parens" do
    fn = { "name" => "totalSupply", "inputs" => [] }
    assert_equal "totalSupply()", function_signature_with_params(fn)
  end

  test "function_signature_with_params includes named parameters" do
    fn = {
      "name" => "transfer",
      "inputs" => [
        { "name" => "to", "type" => "address" },
        { "name" => "amount", "type" => "uint256" }
      ]
    }
    assert_equal "transfer(to: address, amount: uint256)", function_signature_with_params(fn)
  end

  test "ai_badge renders only when source is ai" do
    assert_includes ai_badge("ai").to_s, "AI"
    assert_nil ai_badge("real")
    assert_nil ai_badge(nil)
  end

  test "ai_badge is html_safe and carries a tooltip" do
    html = ai_badge("ai")
    assert html.html_safe?
    assert_match(/title=/, html)
  end

  test "function_signature_with_params omits empty names" do
    fn = {
      "name" => "mixed",
      "inputs" => [
        { "name" => "", "type" => "address" },
        { "name" => "amount", "type" => "uint256" }
      ]
    }
    assert_equal "mixed(address, amount: uint256)", function_signature_with_params(fn)
  end

  # ---------- smart_format_output: ERC-20 decimals scaling ----------

  def erc20_live_values(decimals:, symbol:)
    {
      "decimals()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ decimals ]),
      "symbol()"   => ChainReader::Multicall3Client::Result.new(success: true, values: [ symbol ])
    }
  end

  test "smart_format_output scales totalSupply for ERC-20 contracts using decimals() and symbol()" do
    @classification = OpenStruct.new(protocol_key: "erc20")
    @live_values = erc20_live_values(decimals: 6, symbol: "USDC")
    fn = { "name" => "totalSupply", "outputs" => [ { "type" => "uint256" } ] }

    assert_equal "55,046,395,721.80 USDC",
                 smart_format_output(55_046_395_721_805_492, fn["outputs"][0], fn)
  end

  test "smart_format_output strips fractional part when scaled value is whole" do
    @classification = OpenStruct.new(protocol_key: "erc20")
    @live_values = erc20_live_values(decimals: 18, symbol: "DAI")
    fn = { "name" => "totalSupply", "outputs" => [ { "type" => "uint256" } ] }

    # 1_000 DAI exactly → 1e21 wei → "1,000 DAI", no trailing .00
    assert_equal "1,000 DAI", smart_format_output(1_000 * 10**18, fn["outputs"][0], fn)
  end

  test "smart_format_output falls back to raw when classification is not erc20" do
    @classification = OpenStruct.new(protocol_key: "uniswap_v3_pool")
    @live_values = erc20_live_values(decimals: 6, symbol: "USDC")
    fn = { "name" => "totalSupply", "outputs" => [ { "type" => "uint256" } ] }

    assert_equal "55,046,395,721,805,492",
                 smart_format_output(55_046_395_721_805_492, fn["outputs"][0], fn)
  end

  test "smart_format_output falls back to raw for non-totalSupply functions even on ERC-20" do
    @classification = OpenStruct.new(protocol_key: "erc20")
    @live_values = erc20_live_values(decimals: 6, symbol: "USDC")
    fn = { "name" => "nonce", "outputs" => [ { "type" => "uint256" } ] }

    assert_equal "42", smart_format_output(42, fn["outputs"][0], fn)
  end

  test "smart_format_output falls back to raw when decimals() live value is missing" do
    @classification = OpenStruct.new(protocol_key: "erc20")
    @live_values = {
      "symbol()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USDC" ])
      # no decimals()
    }
    fn = { "name" => "totalSupply", "outputs" => [ { "type" => "uint256" } ] }

    assert_equal "55,046,395,721,805,492",
                 smart_format_output(55_046_395_721_805_492, fn["outputs"][0], fn)
  end

  test "smart_format_output omits symbol suffix when symbol() live value is missing" do
    @classification = OpenStruct.new(protocol_key: "erc20")
    @live_values = {
      "decimals()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ 6 ])
    }
    fn = { "name" => "totalSupply", "outputs" => [ { "type" => "uint256" } ] }

    assert_equal "55,046,395,721.80",
                 smart_format_output(55_046_395_721_805_492, fn["outputs"][0], fn)
  end

  test "render_live_result decimals-scales totalSupply for ERC-20 contracts" do
    @classification = OpenStruct.new(protocol_key: "erc20")
    @live_values = erc20_live_values(decimals: 6, symbol: "USDC")
    result = ChainReader::Multicall3Client::Result.new(success: true, values: [ 55_046_395_721_805_492 ])
    fn = { "name" => "totalSupply", "outputs" => [ { "type" => "uint256" } ] }

    html = render_live_result(result, fn)
    assert_includes html, "55,046,395,721.80 USDC"
    refute_includes html, "55,046,395,721,805,492"
  end

  # ---------- contract_display_name ----------

  test "contract_display_name prefers on-chain symbol() over name() for ticker-as-H1" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = {
      "name()"   => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USD Coin" ]),
      "symbol()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USDC" ])
    }
    assert_equal "USDC", contract_display_name
  end

  test "contract_display_name falls back to name() when symbol() is missing" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = {
      "name()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USD Coin" ])
    }
    assert_equal "USD Coin", contract_display_name
  end

  test "contract_display_name falls back to contract.name when neither on-chain call is available" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = {}
    assert_equal "FiatTokenV2_2", contract_display_name
  end

  test "contract_display_name returns 'Unknown Contract' when everything is empty" do
    @contract = OpenStruct.new(name: nil)
    @live_values = {}
    assert_equal "Unknown Contract", contract_display_name
  end

  test "contract_display_name ignores reverted on-chain calls" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = {
      "name()"   => ChainReader::Multicall3Client::Result.new(success: false, error: "reverted"),
      "symbol()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USDC" ])
    }
    assert_equal "USDC", contract_display_name
  end

  test "contract_display_name treats empty-string on-chain values as absent" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = {
      "name()"   => ChainReader::Multicall3Client::Result.new(success: true, values: [ "" ]),
      "symbol()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USDC" ])
    }
    assert_equal "USDC", contract_display_name
  end

  test "contract_display_name is nil-safe when @live_values is nil" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = nil
    assert_equal "FiatTokenV2_2", contract_display_name
  end

  test "contract_display_name prefers @protocol_adapter.display_name over on-chain symbol()/name()" do
    @contract = OpenStruct.new(name: "UniswapV3Pool")
    @live_values = {
      "symbol()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "UNI-V3" ]),
      "name()"   => ChainReader::Multicall3Client::Result.new(success: true, values: [ "Accidental Name" ])
    }
    @protocol_adapter = OpenStruct.new(display_name: "USDC/WETH 0.05%")
    assert_equal "USDC/WETH 0.05%", contract_display_name
  end

  test "contract_display_name falls through when @protocol_adapter.display_name is nil" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = {
      "name()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USD Coin" ])
    }
    @protocol_adapter = OpenStruct.new(display_name: nil)
    assert_equal "USD Coin", contract_display_name
  end

  test "contract_display_name falls through when @protocol_adapter is nil" do
    @contract = OpenStruct.new(name: "FiatTokenV2_2")
    @live_values = {
      "name()" => ChainReader::Multicall3Client::Result.new(success: true, values: [ "USD Coin" ])
    }
    @protocol_adapter = nil
    assert_equal "USD Coin", contract_display_name
  end

  # ---------- explorer_address_url / explorer_name / truncate_address ----------

  test "explorer_address_url maps supported chain slugs to their block explorer" do
    eth      = OpenStruct.new(slug: "eth")
    base     = OpenStruct.new(slug: "base")
    arbitrum = OpenStruct.new(slug: "arbitrum")
    optimism = OpenStruct.new(slug: "optimism")
    bnb      = OpenStruct.new(slug: "bnb")
    polygon  = OpenStruct.new(slug: "polygon")
    arc      = OpenStruct.new(slug: "arc")

    assert_equal "https://etherscan.io/address/0xabc",            explorer_address_url(eth,      "0xabc")
    assert_equal "https://basescan.org/address/0xabc",            explorer_address_url(base,     "0xabc")
    assert_equal "https://arbiscan.io/address/0xabc",             explorer_address_url(arbitrum, "0xabc")
    assert_equal "https://optimistic.etherscan.io/address/0xabc", explorer_address_url(optimism, "0xabc")
    assert_equal "https://bscscan.com/address/0xabc",             explorer_address_url(bnb,      "0xabc")
    assert_equal "https://polygonscan.com/address/0xabc",         explorer_address_url(polygon,  "0xabc")
    assert_equal "https://arc.etherscan.io/address/0xabc",        explorer_address_url(arc,      "0xabc")
  end

  test "explorer_tx_url maps Arc transactions to ArcScan" do
    assert_equal "https://arc.etherscan.io/tx/0xdef", explorer_tx_url(OpenStruct.new(slug: "arc"), "0xdef")
  end

  test "explorer_address_url returns nil for unknown chain slug" do
    assert_nil explorer_address_url(OpenStruct.new(slug: "solana"), "0xabc")
  end

  test "explorer_name returns the human explorer name per chain" do
    assert_equal "Etherscan",   explorer_name(OpenStruct.new(slug: "eth"))
    assert_equal "Basescan",    explorer_name(OpenStruct.new(slug: "base"))
    assert_equal "Arbiscan",    explorer_name(OpenStruct.new(slug: "arbitrum"))
    assert_equal "Etherscan",   explorer_name(OpenStruct.new(slug: "optimism"))
    assert_equal "BscScan",     explorer_name(OpenStruct.new(slug: "bnb"))
    assert_equal "Polygonscan", explorer_name(OpenStruct.new(slug: "polygon"))
    assert_equal "ArcScan",     explorer_name(OpenStruct.new(slug: "arc"))
    assert_equal "explorer",    explorer_name(OpenStruct.new(slug: "zzz"))
  end

  test "truncate_address shortens long 0x addresses to 6+4 with ellipsis" do
    assert_equal "0xa0b8…eb48", truncate_address("0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48")
  end

  test "truncate_address returns nil for non-strings or malformed input" do
    assert_nil truncate_address(nil)
    assert_nil truncate_address(42)
    assert_nil truncate_address("0xabc") # too short to truncate meaningfully
  end

  # ---------- format_native_balance / _precise ----------

  test "format_native_balance renders 2dp and strips trailing .00" do
    # 1.8 ETH exactly
    assert_equal "1.80 ETH", format_native_balance(BigDecimal("1.8") * BigDecimal("1e18"), "ETH")
    # whole number, should drop .00
    assert_equal "1,000 ETH", format_native_balance(1_000 * 10**18, "ETH")
    # sub-cent rounds DOWN, not up
    assert_equal "0 ETH", format_native_balance(9_000_000_000_000_000, "ETH") # 0.009 ETH
  end

  test "format_native_balance returns nil for nil input" do
    assert_nil format_native_balance(nil, "ETH")
  end

  test "format_native_balance_precise renders 6dp padded" do
    assert_equal "1.800000 ETH", format_native_balance_precise(BigDecimal("1.8") * BigDecimal("1e18"), "ETH")
    assert_equal "0.009000 ETH", format_native_balance_precise(9_000_000_000_000_000, "ETH")
    assert_equal "1,000.000000 ETH", format_native_balance_precise(1_000 * 10**18, "ETH")
  end

  test "format_native_balance handles MATIC symbol" do
    assert_equal "5.50 MATIC", format_native_balance(BigDecimal("5.5") * BigDecimal("1e18"), "MATIC")
  end

  # ---------- block-anchored freshness ----------

  test "panel_freshness_tag emits a single header for adapter panels" do
    data = { block_number: 19_234_567, fetched_at: 4.seconds.ago }
    tag = panel_freshness_tag(data)
    refute_nil tag
    assert_match "Block #19,234,567", tag
    assert_match "4s ago", tag
  end

  test "panel_freshness_tag returns nil when block_number is missing" do
    assert_nil panel_freshness_tag({ block_number: nil, fetched_at: Time.current })
    assert_nil panel_freshness_tag(nil)
  end

  test "format_v3_liquidity renders huge uint128 as scientific notation with unicode superscript" do
    assert_equal "3.10 × 10¹⁸", format_v3_liquidity(3_100_979_877_751_951_506)
    assert_equal "1.00 × 10¹⁵", format_v3_liquidity(1_000_000_000_000_000)
    assert_equal "1.50 × 10¹⁸", format_v3_liquidity(1_500_000_000_000_000_000)
  end

  test "format_v3_liquidity falls through to plain delimited form for small numbers" do
    assert_equal "0", format_v3_liquidity(0)
    assert_equal "9,999", format_v3_liquidity(9_999)
    assert_equal "1,234", format_v3_liquidity(1_234)
  end

  test "format_v3_liquidity passes through non-integers as-is" do
    assert_equal "n/a", format_v3_liquidity("n/a")
    assert_equal "3.14", format_v3_liquidity(3.14)
  end

  test "round_sig_figs trims float to N significant digits" do
    assert_equal 0.0004329, round_sig_figs(0.0004329112809858773, 4)
    assert_equal 1235.0,    round_sig_figs(1234.5678, 4)  # 4th sig fig rounds 1234.5… up
    assert_equal 0.001,     round_sig_figs(0.001, 4)
    assert_equal 0,         round_sig_figs(0, 4)
  end

  test "round_sig_figs leaves non-numerics alone" do
    assert_equal "abc", round_sig_figs("abc", 4)
    assert_nil round_sig_figs(nil, 4)
  end

  test "to_superscript replaces digits with unicode superscript and preserves minus" do
    assert_equal "⁰",   to_superscript(0)
    assert_equal "¹⁸",  to_superscript(18)
    assert_equal "⁻⁵",  to_superscript(-5)
    assert_equal "²⁰²⁶", to_superscript(2026)
  end

  test "time_ago_short formats seconds, minutes, hours and now" do
    assert_equal "now", time_ago_short(Time.current)
    assert_equal "23s", time_ago_short(23.seconds.ago)
    assert_equal "4m",  time_ago_short(4.minutes.ago - 1.second)
    assert_equal "2h",  time_ago_short(2.hours.ago - 1.second)
    assert_equal "now", time_ago_short(nil)
  end

  # ---------- admin_risk_flag_label / _badge_class / _value ----------

  test "admin_risk_flag_label titlecases and unsnakes" do
    assert_equal "Upgradeable", admin_risk_flag_label("upgradeable")
    assert_equal "Role Based",  admin_risk_flag_label("role_based")
    assert_equal "Blacklistable", admin_risk_flag_label(:blacklistable)
  end

  test "admin_risk_badge_class maps each flag to its DaisyUI semantic class" do
    assert_equal "badge-warning", admin_risk_badge_class("upgradeable")
    assert_equal "badge-soft badge-warning", admin_risk_badge_class("mintable")
    assert_equal "badge-soft badge-error", admin_risk_badge_class("pausable")
    assert_equal "badge-soft badge-error", admin_risk_badge_class("blacklistable")
    assert_equal "badge-soft badge-error", admin_risk_badge_class("freezable")
    assert_equal "badge-outline", admin_risk_badge_class("ownable")
    assert_equal "badge-outline", admin_risk_badge_class("role_based")
    assert_equal "badge-outline", admin_risk_badge_class("unknown_capability")
  end

  test "admin_risk_value formats booleans as literal true/false strings" do
    assert_equal "true",  admin_risk_value({ type: "bool", value: true })
    assert_equal "false", admin_risk_value({ type: "bool", value: false })
    # nil bool — current contract is to show "false" so the UI never renders
    # an empty cell next to a control label.
    assert_equal "false", admin_risk_value({ type: "bool", value: nil })
  end

  test "admin_risk_value lowercases addresses for canonical rendering" do
    assert_equal "0xdeadbeef", admin_risk_value({ type: "address", value: "0xDeAdBeEf" })
    # nil address: must not raise — render empty string so the row is still
    # safe to wrap in a <dd> tag.
    assert_equal "", admin_risk_value({ type: "address", value: nil })
  end

  test "admin_risk_value renders other types via to_s" do
    assert_equal "0", admin_risk_value({ type: "uint256", value: 0 })
    assert_equal "1234567890123456789012345678901234567890",
                 admin_risk_value({ type: "uint256", value: 1234567890123456789012345678901234567890 })
    assert_equal "", admin_risk_value({ type: "string", value: nil })
  end

  test "compact_usd and rate_pct format market figures" do
    assert_equal "$869M", compact_usd(869_005_128)
    assert_equal "$21.9B", compact_usd(21_851_795_465)
    assert_equal "$950", compact_usd(950)
    assert_equal "—", compact_usd(nil)
    assert_equal "4.73%", rate_pct(0.0473)
    assert_equal "0.00%", rate_pct(0.0)
    assert_equal "—", rate_pct(nil)
  end

  test "partition_constants puts ALL_CAPS getters after state getters" do
    functions = %w[DOMAIN_SEPARATOR name MINTER totalSupply].map { |name| { "name" => name } }
    state, constants = partition_constants(functions)

    assert_equal %w[name totalSupply], state.map { |fn| fn["name"] }
    assert_equal %w[DOMAIN_SEPARATOR MINTER], constants.map { |fn| fn["name"] }
  end

  test "control_holder_label describes each kind of holder" do
    assert_nil control_holder_label(nil)
    assert_equal "Wallet (EOA)", control_holder_label({ kind: "wallet" })
    assert_equal "6 of 10 multisig", control_holder_label({ kind: "multisig", threshold: 6, owner_count: 10 })
    assert_equal "Timelock, 48h delay", control_holder_label({ kind: "timelock", delay_seconds: 172_800 })
    assert_equal "Timelock, 1.5h delay", control_holder_label({ kind: "timelock", delay_seconds: 5400 })
    assert_equal "Contract", control_holder_label({ kind: "contract" })
    assert_equal "Contract, owned by 0xaaaa…aaaa", control_holder_label({ kind: "contract", owner: "0x#{'a' * 40}" })
  end
end
