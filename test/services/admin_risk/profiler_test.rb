require "test_helper"

class AdminRisk::ProfilerTest < ActiveSupport::TestCase
  setup do
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown do
    Rails.cache = @original_cache
  end

  def usdc_like_abi
    functions = [
      [ "paused", [], "bool", "view" ],
      [ "owner", [], "address", "view" ],
      [ "masterMinter", [], "address", "view" ],
      [ "pauser", [], "address", "view" ],
      [ "blacklister", [], "address", "view" ],
      [ "rescuer", [], "address", "view" ],
      [ "configureMinter", [ "address", "uint256" ], "bool", "nonpayable" ],
      [ "mint", [ "address", "uint256" ], "bool", "nonpayable" ],
      [ "pause", [], nil, "nonpayable" ],
      [ "unpause", [], nil, "nonpayable" ],
      [ "blacklist", [ "address" ], nil, "nonpayable" ],
      [ "unBlacklist", [ "address" ], nil, "nonpayable" ]
    ].map do |name, inputs, output, mutability|
      {
        "type" => "function",
        "name" => name,
        "inputs" => inputs.map { |type| { "type" => type } },
        "outputs" => output ? [ { "type" => output } ] : [],
        "stateMutability" => mutability
      }
    end

    events = %w[MinterConfigured Blacklisted UnBlacklisted PauserChanged BlacklisterChanged].map do |name|
      { "type" => "event", "name" => name, "inputs" => [] }
    end

    functions + events
  end

  test "detects stablecoin admin capabilities and reads current controls" do
    contract = Contract.create!(
      chain: chains(:ethereum),
      address: "0x" + "a" * 40,
      name: "FiatTokenV2_2",
      abi: usdc_like_abi
    )
    results = [
      ChainReader::Multicall3Client::Result.new(success: true, values: [ false ]),
      ChainReader::Multicall3Client::Result.new(success: true, values: [ "0x1111111111111111111111111111111111111111" ]),
      ChainReader::Multicall3Client::Result.new(success: true, values: [ "0x2222222222222222222222222222222222222222" ]),
      ChainReader::Multicall3Client::Result.new(success: true, values: [ "0x3333333333333333333333333333333333333333" ]),
      ChainReader::Multicall3Client::Result.new(success: true, values: [ "0x4444444444444444444444444444444444444444" ]),
      ChainReader::Multicall3Client::Result.new(success: true, values: [ "0x0000000000000000000000000000000000000000" ])
    ]

    stub_class_method(ChainReader::Multicall3Client, :call,
      ->(**_) { batch_of(results, block_number: 24_000_000) }) do
      profile = AdminRisk::Profiler.call(contract: contract)

      assert profile.success?
      assert_includes profile.risk_flags, "mintable"
      assert_includes profile.risk_flags, "pausable"
      assert_includes profile.risk_flags, "blacklistable"
      assert_equal 24_000_000, profile.block_number
      assert_equal %w[paused owner master_minter pauser blacklister rescuer], profile.controls.map { |c| c[:key] }
      refute_respond_to profile, :recent_governance
      assert_match(/mintable/, profile.summary)
    end
  end

  test "detects blacklists under the names other issuers use" do
    {
      "Tether" => %w[addBlackList removeBlackList isBlackListed destroyBlackFunds],
      "newer Tether" => %w[addToBlockedList removeFromBlockedList destroyBlockedFunds],
      "StakedUSDe" => %w[addToBlacklist removeFromBlacklist],
      "Honey" => %w[setBlacklisted isBlacklistedWallet]
    }.each_with_index do |(issuer, names), i|
      contract = Contract.create!(chain: chains(:ethereum), address: "0xb1ac#{i.to_s * 36}", name: issuer, abi: functions_abi(names))

      profile = AdminRisk::Profiler.call(contract: contract)

      assert_equal [ "blacklistable" ], profile.risk_flags, issuer
      assert_equal names, profile.evidence.map { |e| e[:name] }, issuer
      assert_equal "Detected blacklistable controls from the verified ABI.", profile.summary, issuer
    end
  end

  test "detects Tether's issue as minting" do
    contract = contracts(:empty_contract)
    contract.update!(abi: functions_abi(%w[issue redeem]))

    profile = AdminRisk::Profiler.call(contract: contract)

    assert_equal [ "mintable" ], profile.risk_flags
    assert_equal %w[issue], profile.evidence.map { |e| e[:name] }
  end

  test "does not read Dai's deny as a blacklist" do
    contract = contracts(:empty_contract)
    contract.update!(abi: functions_abi(%w[rely deny wards]))

    refute_includes AdminRisk::Profiler.call(contract: contract).risk_flags, "blacklistable"
  end

  def functions_abi(names)
    names.map do |name|
      { "type" => "function", "name" => name, "inputs" => [ { "type" => "address" } ], "outputs" => [], "stateMutability" => "nonpayable" }
    end
  end

  test "returns neutral profile when no privileged controls are detected" do
    contract = contracts(:empty_contract)
    contract.update!(abi: [ { "type" => "function", "name" => "name", "inputs" => [], "outputs" => [ { "type" => "string" } ], "stateMutability" => "view" } ])

    profile = AdminRisk::Profiler.call(contract: contract)

    assert profile.success?
    assert_empty profile.risk_flags
    assert_empty profile.controls
    assert_equal "No admin risk controls detected from the verified ABI.", profile.summary
  end

  test "uses implementation address as upgradeability evidence when present" do
    contract = contracts(:empty_contract)
    contract.update!(abi: [], implementation_address: "0x" + "b" * 40)

    profile = AdminRisk::Profiler.call(contract: contract)

    assert_includes profile.risk_flags, "upgradeable"
    assert_equal "implementation", profile.controls.first[:key]
    assert_equal "proxy", profile.controls.first[:source]
  end

  test "emits warning when upgradeable is inferred from ABI but no implementation control read" do
    # ABI advertises an upgradeTo() write function but provides no zero-arg
    # implementation() view and no EIP-1967 implementation_address. The
    # profile should still flag the contract as upgradeable, AND emit a
    # warning that the proxy storage couldn't be resolved — so a downstream
    # reader doesn't mistake an empty controls list for "no proxy here."
    contract = Contract.create!(
      chain: chains(:ethereum),
      address: "0x" + "c" * 40,
      name: "PretendUpgradeable",
      abi: [
        { "type" => "function", "name" => "upgradeTo",
          "inputs" => [ { "type" => "address" } ], "outputs" => [],
          "stateMutability" => "nonpayable" }
      ]
    )

    profile = AdminRisk::Profiler.call(contract: contract)

    assert profile.success?
    assert_includes profile.risk_flags, "upgradeable"
    assert_empty profile.controls
    assert profile.warnings.any? { |w| w.include?("Upgradeability inferred") },
           "expected the 'inferred upgradeability' warning, got: #{profile.warnings.inspect}"
  end

  test "tolerates Multicall3 failure and still returns a successful profile with ABI-derived flags" do
    # Even if the on-chain control read crashes (RPC down, batch malformed),
    # the ABI-derived risk_flags must still surface so the page is useful
    # offline. controls=[] and block_number=nil tell the caller the live
    # read failed without poisoning the whole render.
    contract = Contract.create!(
      chain: chains(:ethereum),
      address: "0x" + "d" * 40,
      name: "PartialReadable",
      abi: usdc_like_abi
    )

    stub_class_method(ChainReader::Multicall3Client, :call,
      ->(**_) { raise StandardError, "multicall down" }) do
      profile = AdminRisk::Profiler.call(contract: contract)

      assert profile.success?, "Multicall3 failure must not propagate to caller"
      assert_includes profile.risk_flags, "mintable"
      assert_includes profile.risk_flags, "pausable"
      assert_empty profile.controls
      assert_nil profile.block_number
    end
  end

  test "returns error Result when capability detection raises unexpectedly" do
    # Top-level rescue safety net: any unexpected crash inside the profiler
    # surfaces as Result#error rather than bringing down the contract page.
    contract = contracts(:uni_token)
    contract.define_singleton_method(:events) { raise StandardError, "events crashed" }

    profile = AdminRisk::Profiler.call(contract: contract)

    refute profile.success?
    assert_equal "events crashed", profile.error
    assert_equal "Could not build admin risk profile.", profile.summary
    assert_empty profile.risk_flags
  end

  test "adds the proxy admin after the implementation and tags each address with its holder" do
    contract = Contract.create!(chain: chains(:ethereum), address: "0x" + "7" * 40, name: "Proxy", implementation_address: "0x" + "8" * 40, abi: [])
    admin = "0x" + "9" * 40
    asked = nil
    holders = ->(chain:, addresses:) { asked = addresses; { admin => { kind: "wallet" } } }

    profile = stub_class_method(ChainReader::ControlHolders, :proxy_admin, ->(**) { admin }) do
      stub_class_method(ChainReader::ControlHolders, :call, holders) { AdminRisk::Profiler.call(contract: contract) }
    end

    assert_equal %w[implementation proxy_admin], profile.controls.map { |c| c[:key] }
    assert_equal({ kind: "wallet" }, profile.controls.last[:holder])
    assert_equal [ admin ], asked, "the implementation is code, not a holder"
  end
end
