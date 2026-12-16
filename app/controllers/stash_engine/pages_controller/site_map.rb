require 'nokogiri'
module StashEngine
  class PagesController
    class SiteMap
      include StashEngine::PagesHelper
      include Rails.application.routes.url_helpers

      attr_accessor :per_page, :count, :latest_update

      def initialize
        @per_page = 1000
        results = Rails.cache.fetch('sitemap_index', expires_in: 1.day) do
          service = StashApi::SolrSearchService.new(query: '*', filters: { 'sort' => 'updated_at_dt desc' })
          result = service.search(fields: 'dc_identifier_s updated_at_dt')
          result['response']
        end
        @latest_update = results.dig('docs', 0, 'updated_at_dt')
        @count = results['numFound']
      end

      def pages
        return 0 if count == 0

        ((count - 1) / per_page) + 1
      end

      def sitemap_index
        builder = Nokogiri::XML::Builder.new(encoding: 'UTF-8') do |xml|
          xml.sitemapindex('xmlns' => 'http://www.sitemaps.org/schemas/sitemap/0.9') do
            xml.sitemap do
              xml.loc sitemap_url(format: 'xml', page: 0)
              xml.lastmod deploy_date
            end
            1.upto(pages) do |i|
              xml.sitemap do
                xml.loc sitemap_url(format: 'xml', page: i)
                xml.lastmod i == pages ? latest_update : deploy_date
              end
            end
          end
        end
        builder.to_xml
      end

      def sitemap_page(page)
        results = Rails.cache.fetch("sitemap_page_#{page}", expires_in: 1.day) do
          service = StashApi::SolrSearchService.new(query: '*', filters: { 'sort' => 'updated_at_dt asc' })
          result = service.search(page: page, per_page: @per_page, fields: 'dc_identifier_s updated_at_dt')
          result['response']['docs']
        end

        builder = Nokogiri::XML::Builder.new(encoding: 'UTF-8') do |xml|
          xml.urlset('xmlns' => 'http://www.sitemaps.org/schemas/sitemap/0.9') do
            results.each do |id|
              xml.url do
                xml.loc Rails.application.routes.url_helpers.show_url(id['dc_identifier_s'])
                xml.lastmod id['updated_at_dt']
              end
            end
          end
        end
        builder.to_xml
      end

      def sitemap_static
        builder = Nokogiri::XML::Builder.new(encoding: 'UTF-8') do |xml|
          xml.urlset('xmlns' => 'http://www.sitemaps.org/schemas/sitemap/0.9') do
            public_pages.each_value do |url|
              xml.url do
                xml.loc url
                xml.lastmod deploy_date
              end
            end
            HELP_PAGES.each do |page|
              xml.url do
                xml.loc "#{ROOT_URL}#{page[:path]}"
                xml.lastmod deploy_date
              end
            end
          end
        end
        builder.to_xml
      end

      def not_found
        builder = Nokogiri::XML::Builder.new(encoding: 'UTF-8') do |xml|
          xml.error 'Not found'
        end
        builder.to_xml
      end

      private

      def deploy_date
        DateTime.parse(Rails.application.config.assets.version).iso8601
      end
    end
  end
end
