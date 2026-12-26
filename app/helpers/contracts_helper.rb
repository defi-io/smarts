require "bigdecimal"
require "bigdecimal/util"
require "set"

module ContractsHelper
  PAXOS_HALT_SOURCE = [ "Paxos, February 13, 2023", "https://www.paxos.com/newsroom/paxos-will-halt-minting-new-busd-tokens" ].freeze

  # Sources for the notes under a contract header; the text is in the locale
  # files under contracts.notes.<slug>.
  CONTRACT_NOTE_SOURCES = {
    "busd-eth" => [
      PAXOS_HALT_SOURCE,
      [ "paxosglobal/busd-contract", "https://github.com/paxosglobal/busd-contract" ]
    ],
    "busd-bnb" => [
      PAXOS_HALT_SOURCE,
      [ "NYDFS, April 11, 2023", "https://www.dfs.ny.gov/consumers/alerts/Paxos_and_Binance" ],
      [ "Paxos, December 13, 2022", "https://paxos.com/2022/12/13/statement-from-paxos-on-busd" ]
    ]
  }.freeze

  def contract_chain_name(chain)
    t("contracts.chain_names.#{chain.slug}", default: chain.name)
  end

  # { text:, sources: [[label, url], ...] } or nil.
  def contract_note(slug)
    sources = CONTRACT_NOTE_SOURCES[slug]
    sources && { text: t("contracts.notes.#{slug}"), sources: sources }
  end

  def localized_contract_path(locale: I18n.locale, slug: nil, chain_slug: nil, address: nil, format: nil)
    locale_key = locale.to_s
    route_locale =
      if Article::LOCALE_ROUTE_MAP.key?(locale_key)
        locale_key
      else
        Article.route_locale_for(locale_key)
      end
    base_path =
      if slug.present?
        "/#{slug}"
      elsif chain_slug.present? && address.present?
        "/#{chain_slug}/#{address}"
      end

    return nil if base_path.blank?

    path = route_locale.present? ? "/#{route_locale}#{base_path}" : base_path
    return path unless format.to_s == "md"

    "#{path}.md"
  end

  # Generates the path for a Turbo Frame island sub-resource (live, activity,
  # governance, source). Prefers the slug form when available.
  def contract_island_path(island)
    "#{localized_contract_path(slug: @canonical_slug, chain_slug: @chain.slug, address: @contract.address)}/#{island}"
  end

  # Dispatches by ABI output shape: tuples → (name: val, ...), arrays → [...],
  # scalars → format_abi_value. Prefer this over format_abi_value when you have
  # the full output hash (with components for tuples).
  def format_abi_output(value, output)
    type = output["type"].to_s
    if type == "tuple"
      format_tuple(value, Array(output["components"]))
    elsif type.start_with?("tuple[")
      suffix = type.sub(/\Atuple/, "")
      if suffix == "[]"
        "[" + Array(value).map { |v| format_tuple(v, Array(output["components"])) }.join(", ") + "]"
      else
        # Fixed-size tuple array like tuple[2]: treat as array of tuples
        "[" + Array(value).map { |v| format_tuple(v, Array(output["components"])) }.join(", ") + "]"
      end
    else
      format_abi_value(value, type)
    end
  end

  # Format a single decoded ABI value for inline display.
  # Types handled: uint/int*, bool, address, string, bytes*, arrays (shallow).
  def format_abi_value(value, type)
    case type
    when /\A(u?int)(\d*)\z/
      format_integer(value)
    when "bool"
      value ? "true" : "false"
    when "address"
      value.to_s.downcase
    when "string"
      value.to_s.length > 80 ? "#{value.to_s[0, 77]}..." : value.to_s
    when /\Abytes\d+\z/, "bytes"
      "0x" + value.to_s.unpack1("H*")
    when /\A(.+)\[\]\z/
      inner = $1
      "[" + Array(value).map { |v| format_abi_value(v, inner) }.join(", ") + "]"
    else
      value.inspect
    end
  end

  # Given a Multicall3Client::Result + ABI function hash, return an inline HTML-safe
  # string ready to drop next to the function name. Returns nil if there's nothing useful.
  def render_live_result(result, fn)
    return nil unless result

    if !result.success
      return content_tag(:span, "reverted", class: "text-error text-xs font-mono")
    end

    outputs = Array(fn["outputs"])
    return nil if outputs.empty? || result.values.empty?

    parts = result.values.each_with_index.map do |v, i|
      smart_format_output(v, outputs[i], fn)
    end

    content_tag(:span, "→ #{parts.join(', ')}", class: "text-success text-xs font-mono break-all")
  end

  # Block-anchored freshness header for protocol adapter panels (Uniswap V3,
  # ERC-20). Reads block_number + fetched_at off the panel data hash. Returns
  # nil if either is missing (older cached payload still in flight).
  def panel_freshness_tag(data)
    return nil unless data.is_a?(Hash)

    block = data[:block_number]
    return nil unless block

    fetched = data[:fetched_at]
    label =
      if fetched
        "as of Block ##{number_with_delimiter(block)} · #{freshness_phrase(fetched)}"
      else
        "as of Block ##{number_with_delimiter(block)}"
      end

    content_tag(:span, label, class: "text-xs opacity-60 font-mono",
                title: "Read at chain block ##{block}; cached for up to 60s.")
  end

  # Forgiving ISO8601 → Time parser for inline use in views. Returns nil on
  # blank/garbage so `time_ago_short(parse_iso(value))` reads cleanly.
  def parse_iso(value)
    return nil if value.blank?

    Time.iso8601(value.to_s)
  rescue ArgumentError
    nil
  end

  def polymarket_panel_frame(&block)
    turbo_frame_tag(
      "polymarket_panel",
      data: {
        controller: "polymarket-prices-poll",
        polymarket_prices_poll_interval_value: 30_000,
        polymarket_prices_poll_frame_id_value: "polymarket_panel"
      },
      &block
    )
  end

  # Compact "23s" / "4m" / "1h" formatter. Returns "now" for sub-second /
  # missing input. Use freshness_phrase for the user-facing "23s ago" form.
  def time_ago_short(time)
    return "now" unless time
    seconds = (Time.current - time).to_i
    return "now" if seconds < 1
    return "#{seconds}s" if seconds < 60
    return "#{seconds / 60}m" if seconds < 3600
    "#{seconds / 3600}h"
  end

  # User-facing phrase: "just now" when sub-second, "23s ago" / "4m ago" /
  # "2h ago" otherwise. Avoids the awkward "now ago" rendering.
  def freshness_phrase(time)
    return "just now" unless time
    seconds = (Time.current - time).to_i
    return "just now" if seconds < 1
    "#{time_ago_short(time)} ago"
  end

  # Constants such as DOMAIN_SEPARATOR rarely change what a reader does, so the
  # docs list them after the functions that describe current state.
  def partition_constants(functions)
    functions.partition { |fn| !fn["name"].to_s.match?(/\A[A-Z][A-Z0-9_]+\z/) }
  end

  # "$869M" / "$21.9B" for market-size figures; "—" when the price is missing.
  def compact_usd(value)
    return "—" if value.nil?

    "$" + number_to_human(value, precision: 3, significant: true, format: "%n%u",
                          units: { thousand: "K", million: "M", billion: "B", trillion: "T" })
  end

  # 0.0473 → "4.73%"; "—" for nil.
  def rate_pct(value)
    return "—" if value.nil?

    format("%.2f%%", value * 100)
  end

  # Renders a Uniswap V3 raw `liquidity()` value (a uint128 sqrt-formula
  # intermediate, not USD) as e.g. "3.27 × 10¹⁸" so it stops looking like
  # "32 quintillion dollars" to the unsuspecting reader.
  def format_v3_liquidity(n)
    return n.to_s unless n.is_a?(Integer)
    return number_with_delimiter(n) if n.zero? || n.abs < 10_000

    exp = Math.log10(n.abs).floor
    mantissa = n.to_f / (10.0**exp)
    "#{format('%.2f', mantissa)} × 10#{to_superscript(exp)}"
  end

  # Rounds a float to N significant figures for human-readable display.
  # Uses %g which already does this — wrap to lock the spec.
  def round_sig_figs(n, sig = 4)
    return n unless n.is_a?(Numeric)
    return 0 if n.zero?
    format("%.#{sig}g", n).to_f
  end

  SUPERSCRIPT_DIGITS = { "0" => "⁰", "1" => "¹", "2" => "²", "3" => "³", "4" => "⁴",
                         "5" => "⁵", "6" => "⁶", "7" => "⁷", "8" => "⁸", "9" => "⁹",
                         "-" => "⁻" }.freeze

  def to_superscript(n)
    n.to_s.each_char.map { |c| SUPERSCRIPT_DIGITS.fetch(c, c) }.join
  end

  # User-facing block explorer base URL per supported chain. Used by
  # dual-link renderers that want the "↗ Etherscan" counterpart to an
  # on-smarts-md link. Returns nil for unknown chains.
  EXPLORER_BASE_URLS = {
    "eth"      => "https://etherscan.io",
    "base"     => "https://basescan.org",
    "arbitrum" => "https://arbiscan.io",
    "optimism" => "https://optimistic.etherscan.io",
    "bnb"      => "https://bscscan.com",
    "polygon"  => "https://polygonscan.com",
    "arc"      => "https://arc.etherscan.io"
  }.freeze

  def explorer_address_url(chain, address)
    base = EXPLORER_BASE_URLS[chain.slug]
    return nil unless base

    "#{base}/address/#{address}"
  end

  def explorer_tx_url(chain, tx_hash)
    base = EXPLORER_BASE_URLS[chain.slug]
    return nil unless base && tx_hash.present?

    "#{base}/tx/#{tx_hash}"
  end

  def explorer_name(chain)
    case chain.slug
    when "eth"      then "Etherscan"
    when "base"     then "Basescan"
    when "arbitrum" then "Arbiscan"
    when "optimism" then "Etherscan"
    when "bnb"      then "BscScan"
    when "polygon"  then "Polygonscan"
    when "arc"      then "ArcScan"
    else "explorer"
    end
  end

  # Brand-first display name with fallback chain.
  #
  # Etherscan returns the Solidity class name (e.g. "FiatTokenV2_2",
  # "UniswapV3Pool") for many contracts. That's on `contract.name`, but it's
  # rarely what users want to see. We check, in order:
  #
  #   1. Protocol adapter's `display_name` — for non-ERC-20 shapes where the
  #      on-chain name()/symbol() don't exist or aren't descriptive. Example:
  #      UniswapV3Adapter composes "USDC/WETH 0.05%" from token0/token1/fee.
  #   2. On-chain `symbol()` — ticker is what users search and recognize
  #      ("USDC", "WPOL"); also keeps the H1 short and aligns with Etherscan /
  #      DefiLlama / Uniswap conventions. The full name() still shows below in
  #      the ERC-20 panel, so no information is lost.
  #   3. On-chain `name()` — falls through when no symbol() is exposed.
  #   4. `contract.name` — whatever Etherscan handed us.
  #   5. "Unknown Contract" — final safety net.
  def contract_display_name
    @protocol_adapter&.display_name.to_s.presence ||
      live_value("symbol()").to_s.presence ||
      live_value("name()").to_s.presence ||
      @contract&.name.presence ||
      "Unknown Contract"
  end

  # Contract-page header badge for the protocol class. Prefers the classifier,
  # then the resolved protocol adapter, then a shape-based ERC-20 fallback so
  # the page still explains what kind of contract the user is looking at even
  # when classification is unavailable.
  def contract_protocol_badge
    @classification&.display_name.to_s.presence ||
      @protocol_adapter&.protocol_name.to_s.presence ||
      erc20_contract? && "ERC-20 Token"
  end

  # Short one-line explanation for the header. Mirrors the badge fallback so
  # the page can still explain itself when the classifier is missing.
  def contract_protocol_description
    @classification&.description.to_s.presence ||
      @protocol_adapter&.description.to_s.presence ||
      (erc20_contract? ? "Fungible token following the ERC-20 standard." : nil)
  end

  def erc20_contract?
    return true if ProtocolAdapters::GenericErc20Adapter.matches?(@contract)

    abi = @contract&.abi
    return false unless abi.is_a?(Array)

    names = abi.map { |item| [ item["type"], item["name"] ] }.to_set
    names.include?([ "function", "totalSupply" ]) &&
      names.include?([ "function", "approve" ]) &&
      names.include?([ "event", "Transfer" ])
  rescue StandardError
    false
  end

  # Truncated "0xa0b8…eb48" for inline display. First 6 + last 4.
  def truncate_address(addr)
    return nil unless addr.is_a?(String) && addr.start_with?("0x") && addr.length >= 12

    "#{addr[0, 6]}…#{addr[-4..]}"
  end

  def admin_risk_flag_label(flag)
    flag.to_s.tr("_", " ").titleize
  end

  # "3 of 5 multisig", "Timelock, 48h delay", "Wallet (EOA)", …
  def control_holder_label(holder)
    case holder && holder[:kind]
    when "wallet"   then t("contracts.admin_risk.holder.wallet")
    when "multisig" then t("contracts.admin_risk.holder.multisig", threshold: holder[:threshold], count: holder[:owner_count])
    when "timelock" then t("contracts.admin_risk.holder.timelock", hours: number_with_precision(holder[:delay_seconds] / 3600.0, precision: 1, strip_insignificant_zeros: true))
    when "contract"
      holder[:owner] ? t("contracts.admin_risk.holder.owned_contract", owner: "#{holder[:owner].first(6)}…#{holder[:owner].last(4)}") : t("contracts.admin_risk.holder.contract")
    end
  end

  def admin_risk_badge_class(flag)
    case flag.to_s
    when "upgradeable" then "badge-warning"
    when "mintable" then "badge-soft badge-warning"
    when "pausable", "blacklistable", "freezable" then "badge-soft badge-error"
    else "badge-outline"
    end
  end

  def admin_risk_value(control)
    value = control[:value]
    case control[:type]
    when "bool"
      value ? "true" : "false"
    when "address"
      value.to_s.downcase
    else
      value.to_s
    end
  end

  POLYMARKET_FUNCTION_CONTEXT = {
    "matchOrders" => "Core exchange entry point: matches signed Polymarket orders and moves collateral/outcome tokens for the active market path.",
    "cancelOrder" => "Prevents a signed order from being filled later; useful when a trader withdraws liquidity from a Polymarket market.",
    "cancelOrders" => "Batch version of order cancellation for multiple signed Polymarket orders.",
    "validateOrder" => "Checks whether an order is structurally fillable before execution, including signature and exchange constraints.",
    "getOrderStatus" => "Returns the fill/cancel state used to decide whether a Polymarket order can still trade.",
    "PARENT_COLLECTION_ID" => "Identifies the parent collection used when deriving conditional-token positions for this exchange path.",
    "payoutDenominator" => "Non-zero means the condition has a final on-chain payout vector and can be audited from CTF state.",
    "payoutNumerators" => "Stores each outcome's share of the final payout vector for a resolved condition.",
    "prepareCondition" => "Creates the CTF condition that will later hold outcome payout data for a Polymarket market.",
    "reportPayouts" => "Writes the final outcome payout vector into Conditional Tokens after oracle resolution.",
    "redeemPositions" => "Redeems winning or partially winning outcome tokens after a condition has resolved.",
    "prepareQuestion" => "Registers a neg-risk question so a multi-outcome market can be resolved through the adapter path.",
    "reportOutcome" => "Reports the winning outcome for a neg-risk market after oracle resolution."
  }.freeze

  POLYMARKET_EVENT_CONTEXT = {
    "OrderFilled" => "Primary exchange activity signal: a Polymarket order was matched on-chain.",
    "OrderCancelled" => "A signed Polymarket order was invalidated before fill.",
    "ConditionPreparation" => "A new Conditional Tokens condition was prepared for a market.",
    "ConditionResolution" => "A condition received its final on-chain payout vector.",
    "PayoutRedemption" => "Outcome tokens were redeemed after resolution.",
    "QuestionInitialized" => "A market question entered the UMA adapter resolution flow.",
    "QuestionFlagged" => "A UMA question was flagged for review, the on-chain signal Polymarket uses for disputed or abnormal resolution flow.",
    "QuestionResolved" => "The UMA adapter finalized an answer and can drive market settlement.",
    "QuestionPrepared" => "A neg-risk question was prepared for a multi-outcome market."
  }.freeze

  def polymarket_context_for(item)
    return nil unless @protocol_adapter.is_a?(ProtocolAdapters::PolymarketAdapter)
    return nil unless item.is_a?(Hash)

    name = item["name"].to_s
    case item["type"]
    when "function"
      role_prefix = polymarket_role_context_prefix
      context = POLYMARKET_FUNCTION_CONTEXT[name]
      [ role_prefix, context ].compact.join(" ")
    when "event"
      POLYMARKET_EVENT_CONTEXT[name]
    end.presence
  end

  def polymarket_role_context_prefix
    case @protocol_adapter.role
    when :ctf_exchange
      "On the CTF Exchange, this applies to binary Yes/No markets."
    when :neg_risk_exchange
      "On the Neg-Risk Exchange, this applies to multi-outcome markets."
    end
  end

  # Formats a wei amount to a human-friendly eth-units string rounded to 2dp.
  # Returns nil for nil input.
  def format_native_balance(wei, symbol)
    return nil if wei.nil?

    eth = wei.to_d / BigDecimal("1e18")
    rounded = eth.round(2, BigDecimal::ROUND_DOWN)
    whole, frac = rounded.to_s("F").split(".")
    whole_fmt = whole.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse
    frac_padded = (frac.to_s + "00")[0, 2]
    body = frac_padded == "00" ? whole_fmt : "#{whole_fmt}.#{frac_padded}"
    "#{body} #{symbol}"
  end

  # Higher-precision version for developers. Six decimals, no rounding-down.
  def format_native_balance_precise(wei, symbol)
    return nil if wei.nil?

    eth = wei.to_d / BigDecimal("1e18")
    rounded = eth.round(6, BigDecimal::ROUND_DOWN)
    whole, frac = rounded.to_s("F").split(".")
    whole_fmt = whole.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse
    frac_padded = (frac.to_s + "000000")[0, 6]
    "#{whole_fmt}.#{frac_padded} #{symbol}"
  end

  # Small inline marker shown next to AI-generated doc text. Returns nil if
  # the source is "real" or missing so callers can safely `<%= %>` it.
  def ai_badge(source_value)
    return nil unless source_value == "ai"

    content_tag(:span, "AI", class: "badge badge-xs badge-ghost opacity-70 ml-1",
                title: "Generated by Claude from the ABI, not the original source.")
  end

  # Builds a human-readable signature with named parameters:
  # balanceOf(account: address)  —  omits names when unnamed.
  def function_signature_with_params(fn)
    inputs = Array(fn["inputs"])
    return "#{fn['name']}()" if inputs.empty?

    parts = inputs.map do |i|
      name = i["name"].to_s
      name.empty? ? i["type"] : "#{name}: #{i['type']}"
    end

    "#{fn['name']}(#{parts.join(', ')})"
  end

  COMMON_ACTIVITY_EVENTS = %w[Transfer Approval Swap Mint Burn Collect Sync].freeze

  def activity_filter_events(contract)
    names = contract.events.map { |event| event["name"] }.compact.uniq
    common = COMMON_ACTIVITY_EVENTS.select { |name| names.include?(name) }
    common.presence || names.first(5)
  end

  def activity_filter_path(event_name)
    query = request.query_parameters.except("event_name")
    query["event_name"] = event_name.presence || "all"
    qs = query.to_query
    qs.present? ? "#{request.path}?#{qs}" : request.path
  end

  def activity_prompt(reference)
    filter = @activity&.event_filter.presence

    if @classification&.protocol_key == "erc20"
      event = filter || "Transfer"
      "Analyze recent #{event} events for #{reference}. Find whale movements, repeated senders, exchange-like flows, zero-value transfers, routing paths, and unusual patterns."
    elsif @protocol_adapter&.class&.type_tag == "uniswap_v3_pool"
      event = filter || "Swap"
      "Analyze recent #{event} events for #{reference}. Find large swaps, repeated traders, unusual price direction, liquidity changes, and routing patterns."
    else
      subject = filter ? "#{filter} events" : "events"
      "Analyze recent #{subject} for #{reference}. Identify the most common event types, repeated addresses, large-value fields, and unusual patterns."
    end
  end

  def activity_event_summary(event)
    name = event.respond_to?(:event) ? event.event.to_s : ""
    args = event.respond_to?(:args) && event.args.respond_to?(:to_h) ? event.args.to_h : {}

    if name == "Transfer"
      amount = args["value"] || args["amount"] || args["rawAmount"]
      return nil unless args["from"] && args["to"] && amount

      "#{truncate_address(args['from']) || args['from']} → #{truncate_address(args['to']) || args['to']} · #{format_erc20_event_amount(amount)}"
    elsif name == "Approval"
      amount = args["value"] || args["amount"] || args["rawAmount"]
      owner = args["owner"] || args["src"] || args["from"]
      spender = args["spender"] || args["guy"]
      return nil unless owner && spender && amount

      "#{truncate_address(owner) || owner} approved #{truncate_address(spender) || spender} · #{format_erc20_event_amount(amount)}"
    else
      nil
    end
  end

  def format_activity_arg(value)
    case value
    when Hash
      value.to_json
    when Array
      "[" + value.map { |item| format_activity_arg(item) }.join(", ") + "]"
    when Integer
      format_integer(value)
    when String
      value = normalize_display_string(value)
      if value.match?(/\A0x[0-9a-fA-F]{40}\z/)
        value.downcase
      elsif value.match?(/\A\d+\z/)
        value.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse
      elsif value.start_with?("0x") && value.length > 18
        "#{value[0, 10]}…#{value[-6..]}"
      else
        value
      end
    when nil
      "—"
    else
      value.inspect
    end
  end

  # Same as format_abi_output but with protocol awareness: ERC-20 totalSupply()
  # returns raw uint256 wei, which is unreadable. If @classification marks this
  # contract as ERC-20 and decimals()/symbol() live values are available, render
  # "55,046,395,721.81 USDC" instead of "55,046,395,721,805,492".
  def smart_format_output(value, output, fn)
    if erc20_amount_function?(fn, output)
      scaled = scale_erc20_amount(value)
      return scaled if scaled
    end
    format_abi_output(value, output)
  end

  private

  def erc20_amount_function?(fn, output)
    return false unless @classification&.protocol_key == "erc20"
    return false unless fn["name"] == "totalSupply"

    output["type"].to_s.match?(/\Auint\d*\z/)
  end

  def scale_erc20_amount(raw)
    return nil unless raw.is_a?(Integer)
    decimals = erc20_decimals
    return nil unless decimals

    scaled = (raw.to_d / (BigDecimal(10) ** decimals)).round(2, BigDecimal::ROUND_DOWN)
    whole, frac = scaled.to_s("F").split(".")
    whole_formatted = whole.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse
    frac_padded = (frac.to_s + "00")[0, 2]
    body = frac_padded == "00" ? whole_formatted : "#{whole_formatted}.#{frac_padded}"
    symbol = erc20_symbol
    symbol ? "#{body} #{symbol}" : body
  end

  def erc20_decimals
    live_value("decimals()").then { |v| v.is_a?(Integer) ? v : nil }
  end

  def erc20_symbol
    live_value("symbol()").then { |v| v.is_a?(String) ? v : nil }
  end

  def format_erc20_event_amount(raw)
    raw_int = raw.is_a?(Integer) ? raw : (raw.to_i if raw.is_a?(String) && raw.match?(/\A\d+\z/))
    return format_activity_arg(raw) unless raw_int

    decimals = erc20_decimals
    symbol = erc20_symbol
    return [ format_integer(raw_int), symbol ].compact.join(" ") unless decimals

    scaled = (raw_int.to_d / (BigDecimal(10) ** decimals)).round(6, BigDecimal::ROUND_DOWN)
    whole, frac = scaled.to_s("F").split(".")
    whole_formatted = whole.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse
    frac_trimmed = frac.to_s.sub(/0+\z/, "")
    body = frac_trimmed.present? ? "#{whole_formatted}.#{frac_trimmed}" : whole_formatted
    [ body, symbol ].compact.join(" ")
  end

  def live_value(signature)
    result = @live_values&.dig(signature)
    return nil unless result&.success && result.values.any?
    result.values.first
  end

  def format_integer(n)
    return n.to_s unless n.is_a?(Integer)
    n.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse
  end

  def normalize_display_string(value)
    return value unless value.is_a?(String)

    if value.encoding == Encoding::ASCII_8BIT
      candidate = value.dup.force_encoding(Encoding::UTF_8)
      return candidate if candidate.valid_encoding?

      return "0x#{value.unpack1('H*')}"
    end

    value.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: "�")
  end

  def format_tuple(value, components)
    parts = components.each_with_index.map do |comp, i|
      v = Array(value)[i]
      rendered = format_abi_output(v, comp)
      name = comp["name"].to_s
      name.empty? ? rendered : "#{name}: #{rendered}"
    end
    "(#{parts.join(', ')})"
  end
end
