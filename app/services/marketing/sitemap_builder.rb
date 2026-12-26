# frozen_string_literal: true

module Marketing
  # lastmod is when a page's own data last changed (contract, chain or article
  # row), not its live on-chain values. bin/indexnow submits a page again only
  # when its lastmod moves, so every entry with a database row has one.
  class SitemapBuilder
    Result = Struct.new(:entries, keyword_init: true)

    class << self
      def call(contract_limit: 50)
        new(contract_limit: contract_limit).call
      end
    end

    def initialize(contract_limit:)
      @contract_limit = contract_limit
    end

    def call
      Result.new(
        entries: contract_entries + article_entries + chain_entries + connect_entries
      )
    end

    private

    # The page text lives in the locale files, so there is no real lastmod to give.
    def connect_entries
      [ nil, *Article::LOCALE_ROUTE_MAP.keys ].map do |locale|
        {
          loc: [ SeoHelper::SITE_URL, locale, "connect" ].compact.join("/"),
          changefreq: "monthly",
          priority: "0.7"
        }
      end
    end

    def chain_entries
      I18n.with_locale(:en) do
        chains = Chain.for_display.to_a
        catalog = Contract.where.not(catalog_name: nil).group(:chain_id).maximum(:updated_at)
        lastmods = chains.to_h { |chain| [ chain.id, [ chain.updated_at, catalog[chain.id] ].compact.max ] }

        index_entry = {
          loc: "#{SeoHelper::SITE_URL}/chains",
          lastmod: lastmods.values.max,
          changefreq: "monthly",
          priority: "0.6"
        }

        [ index_entry, *chains.map { |chain| chain_entry(chain, lastmods[chain.id]) } ]
      end
    end

    def chain_entry(chain, lastmod)
      {
        loc: "#{SeoHelper::SITE_URL}#{chain.path}",
        lastmod: lastmod,
        changefreq: "monthly",
        priority: "0.7"
      }
    end

    def contract_entries
      slugs = ContractSlugResolver.canonical_slugs(@contract_limit)
      lastmods = Contract.where(catalog_slug: slugs).pluck(:catalog_slug, :updated_at).to_h
      slugs.map do |slug|
        {
          loc: "#{SeoHelper::SITE_URL}/#{slug}",
          lastmod: lastmods[slug],
          changefreq: "weekly",
          priority: "0.8"
        }
      end
    end

    def article_entries
      Article.published.order(published_at: :desc, slug: :desc).flat_map do |article|
        # a scheduled article is last edited before it goes live
        lastmod = [ article.updated_at, article.published_at ].max
        article.available_locales.map { |locale| [ article.public_path(locale), lastmod ] }
      end.uniq(&:first).map do |path, lastmod|
        {
          loc: "#{SeoHelper::SITE_URL}#{path}",
          lastmod: lastmod,
          changefreq: "monthly",
          priority: "0.6"
        }
      end
    end
  end
end
