# frozen_string_literal: true

# db/seeds.rb only runs on a new database, so existing ones get the template here.
class AddErc4626ProtocolTemplate < ActiveRecord::Migration[8.1]
  class Template < ActiveRecord::Base
    self.table_name = "protocol_templates"
  end

  SELECTORS = [
    "0x38d52e0f",
    "0x01e1d114",
    "0x07a2d13a",
    "0x6e553f65",
    "0xba087652",
    "0x18160ddd",
    "0x70a08231",
    "0xa9059cbb"
  ].freeze # asset, totalAssets, convertToAssets, deposit, redeem, totalSupply, balanceOf, transfer

  def up
    Template.find_or_initialize_by(protocol_key: "erc4626").update!(
      display_name: "ERC-4626 Vault",
      description: "Tokenized vault: shares represent a claim on one underlying asset.",
      match_type: "required_selectors",
      priority: 50,
      required_selectors: SELECTORS
    )
  end

  def down
    Template.where(protocol_key: "erc4626").delete_all
  end
end
