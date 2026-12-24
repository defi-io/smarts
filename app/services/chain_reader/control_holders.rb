# frozen_string_literal: true

module ChainReader
  # Says what kind of account sits behind each privileged address: a wallet
  # (EOA), a Safe-style multisig with its threshold, a timelock with its delay,
  # or another contract (with its owner when it has one).
  #
  # Returns { address => { kind:, … } }. An address whose code can't be read is
  # left out: "couldn't tell" must never be displayed as "wallet".
  class ControlHolders
    CACHE_TTL = 1.hour

    view = ->(name, type) { { "type" => "function", "name" => name, "inputs" => [], "outputs" => [ { "type" => type } ], "stateMutability" => "view" } }
    PROBES = {
      threshold: view.call("getThreshold", "uint256"),
      required: view.call("required", "uint256"),           # pre-Safe MultiSigWallet (USDT's owner)
      owners: view.call("getOwners", "address[]"),
      min_delay: view.call("getMinDelay", "uint256"),       # OpenZeppelin TimelockController
      delay: view.call("delay", "uint256"),                 # Compound-style Timelock …
      grace_period: view.call("GRACE_PERIOD", "uint256"),   # … confirmed by its grace period
      owner: view.call("owner", "address")
    }.freeze

    # Where the admin of a transparent proxy lives: EIP-1967, then the older
    # ZeppelinOS slot that USDC still uses.
    PROXY_ADMIN_SLOTS = %w[
      0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103
      0x10d6a54a4754c8869d6886b5f5d7fbfa5b4522237ea5c60d11bc4e7a1ff9390b
    ].freeze
    ZERO_ADDRESS = "0x#{'0' * 40}"

    def self.call(chain:, addresses:)
      new(chain).call(addresses)
    end

    # The address that can replace a transparent proxy's implementation, or nil.
    def self.proxy_admin(chain:, address:)
      new(chain).proxy_admin(address)
    end

    def initialize(chain)
      @chain = chain
    end

    def call(addresses)
      addresses = addresses.map { |a| a.to_s.downcase }.uniq - [ ZERO_ADDRESS ]
      known = Rails.cache.read_multi(*addresses.map { |a| cache_key(a) })
      missing = addresses.reject { |a| known.key?(cache_key(a)) }
      fresh = classify(missing)
      fresh.each { |address, holder| Rails.cache.write(cache_key(address), holder, expires_in: CACHE_TTL) }

      addresses.index_with { |a| fresh[a] || known[cache_key(a)] }.compact
    rescue StandardError => e
      Rails.logger.warn("[ControlHolders] #{@chain.slug} failed: #{e.class}: #{e.message}")
      {}
    end

    def proxy_admin(address)
      PROXY_ADMIN_SLOTS.each do |slot|
        word = rpc_result(Base.client_for(@chain).eth_get_storage_at(address, slot, "latest"))
        admin = "0x#{word.to_s.delete_prefix('0x').rjust(64, '0').last(40)}".downcase
        return admin unless admin == ZERO_ADDRESS
      end
      nil
    rescue StandardError => e
      Rails.logger.warn("[ControlHolders] proxy admin #{@chain.slug}/#{address} failed: #{e.class}: #{e.message}")
      nil
    end

    private

    def classify(addresses)
      return {} if addresses.empty?

      has_code = addresses.index_with { |a| contract?(a) }
      contracts = addresses.select { |a| has_code[a] }
      wallets = addresses.select { |a| has_code[a] == false }
      wallets.index_with { { kind: "wallet" } }.merge(probe(contracts))
    end

    def probe(addresses)
      return {} if addresses.empty?

      calls = addresses.flat_map { |a| PROBES.values.map { |fn| Multicall3Client::Call.new(target: a, function: fn) } }
      results = Multicall3Client.call(chain: @chain, calls: calls).results
      addresses.zip(results.each_slice(PROBES.size)).to_h do |address, slice|
        [ address, describe(PROBES.keys.zip(slice).to_h { |key, r| [ key, r&.success ? r.values&.first : nil ] }) ]
      end
    end

    def describe(values)
      threshold = values[:threshold] || values[:required]
      if threshold.to_i.positive? && values[:owners].present?
        { kind: "multisig", threshold: threshold, owner_count: values[:owners].size }
      elsif values[:min_delay]
        { kind: "timelock", delay_seconds: values[:min_delay] }
      elsif values[:delay] && values[:grace_period]
        { kind: "timelock", delay_seconds: values[:delay] }
      else
        owner = values[:owner].to_s.downcase
        { kind: "contract", owner: (owner if owner.match?(/\A0x\h{40}\z/) && owner != ZERO_ADDRESS) }.compact
      end
    end

    # nil when the RPC didn't answer. EIP-7702 wallets carry a short 0xef0100
    # designator as code and are still wallets.
    def contract?(address)
      code = rpc_result(Base.client_for(@chain).eth_get_code(address, "latest"))
      code && !(code.delete_prefix("0x").empty? || code.start_with?("0xef0100"))
    end

    def rpc_result(response)
      response.is_a?(Hash) ? response["result"] : response
    end

    def cache_key(address)
      "control_holder:v2:#{@chain.slug}:#{address}"
    end
  end
end
