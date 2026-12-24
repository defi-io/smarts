# frozen_string_literal: true

class ChainsController < ApplicationController
  allow_unauthenticated_access

  def index
    @query = params[:q].to_s.strip
    @chains = Chains::Catalog.all.select { |chain| matches_query?(chain) }
    response.set_header("Vary", "Accept-Language, Cookie")
    expires_in 12.hours, public: true
  end

  def show
    @chain = Chains::Catalog.fetch(params[:slug])
    response.set_header("Vary", "Accept-Language, Cookie")
    expires_in 12.hours, public: true
    respond_to do |format|
      format.html
      format.md { render :show, formats: :md, content_type: "text/markdown" }
    end
  rescue KeyError
    raise ActiveRecord::RecordNotFound, "unknown chain: #{params[:slug]}"
  end

  private

  def matches_query?(chain)
    return true if @query.blank?

    haystack = [
      chain.slug,
      chain.name,
      chain.summary,
      chain.docs_url,
      *chain.contracts.map(&:name),
      *chain.contracts.map(&:slug),
      *chain.contracts.map(&:address),
      *chain.contracts.map(&:kind)
    ].compact.join(" ").downcase

    haystack.include?(@query.downcase)
  end
end
