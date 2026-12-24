require "test_helper"

class ChainReader::ControlHoldersTest < ActiveSupport::TestCase
  Holders = ChainReader::ControlHolders
  A = "0x#{'a' * 40}"
  B = "0x#{'b' * 40}"

  setup do
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown { Rails.cache = @original_cache }

  test "plain and EIP-7702 accounts are wallets" do
    with_rpc(code: { A => "0x", B => "0xef0100#{'1' * 40}" }) do
      assert_equal({ A => { kind: "wallet" }, B => { kind: "wallet" } }, call(A, B))
    end
  end

  test "contracts are told apart by what they answer" do
    {
      { threshold: 6, owners: [ A ] * 10 } => { kind: "multisig", threshold: 6, owner_count: 10 },
      { required: 3, owners: [ A ] * 6 } => { kind: "multisig", threshold: 3, owner_count: 6 },
      { min_delay: 3600 } => { kind: "timelock", delay_seconds: 3600 },
      { delay: 172_800, grace_period: 1 } => { kind: "timelock", delay_seconds: 172_800 },
      { delay: 172_800 } => { kind: "contract" },
      { owner: B.upcase.sub("0X", "0x") } => { kind: "contract", owner: B },
      { owner: Holders::ZERO_ADDRESS } => { kind: "contract" }
    }.each do |answers, expected|
      Rails.cache.clear
      with_rpc(code: { A => "0x6080" }, answers: answers) { assert_equal({ A => expected }, call(A), answers.inspect) }
    end
  end

  test "an address whose code can't be read is left out, not called a wallet" do
    with_rpc(code: { A => nil }) { assert_empty call(A) }
    stub_class_method(ChainReader::Base, :client_for, ->(_) { raise "rpc down" }) { assert_empty call(A) }
  end

  test "ignores the zero address and reuses cached holders" do
    with_rpc(code: { A => "0x" }) { assert_equal [ A ], call(A, Holders::ZERO_ADDRESS).keys }
    stub_class_method(ChainReader::Base, :client_for, ->(_) { flunk "should be cached" }) { assert_equal [ A ], call(A).keys }
  end

  test "proxy_admin reads EIP-1967 first, then the ZeppelinOS slot" do
    zero = "0x#{'0' * 64}"
    word = "0x#{'0' * 24}#{'b' * 40}"
    eip1967, zos = Holders::PROXY_ADMIN_SLOTS

    with_rpc(slots: { eip1967 => word }) { assert_equal B, admin }
    with_rpc(slots: { eip1967 => zero, zos => word }) { assert_equal B, admin }
    with_rpc(slots: { eip1967 => zero, zos => zero }) { assert_nil admin }
  end

  private

  def call(*addresses) = Holders.call(chain: chains(:ethereum), addresses: addresses)
  def admin = Holders.proxy_admin(chain: chains(:ethereum), address: A)

  def with_rpc(code: {}, slots: {}, answers: {}, &block)
    client = Object.new
    client.define_singleton_method(:eth_get_code) { |address, _| { "result" => code[address] } }
    client.define_singleton_method(:eth_get_storage_at) { |_, slot, _| { "result" => slots[slot] } }
    result = ChainReader::Multicall3Client::Result
    batch = lambda do |chain:, calls:|
      results = calls.map do |c|
        value = answers[Holders::PROBES.key(c.function)]
        result.new(success: !value.nil?, values: [ value ].compact)
      end
      ChainReader::Multicall3Client::Batch.new(block_number: 1, results: results)
    end
    stub_class_method(ChainReader::Base, :client_for, ->(_) { client }) do
      stub_class_method(ChainReader::Multicall3Client, :call, batch, &block)
    end
  end
end
