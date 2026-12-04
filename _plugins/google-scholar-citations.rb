require "active_support/all"
require "json"
require "fileutils"
require "nokogiri"
require "open-uri"

module Helpers
  extend ActiveSupport::NumberHelper
end

module Jekyll
  class GoogleScholarCitationsTag < Liquid::Tag
    CACHE_PATH = "_data/scholar_citations.json"
    USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    def self.load_cache
      return {} unless File.exist?(CACHE_PATH)
      JSON.parse(File.read(CACHE_PATH))
    rescue JSON::ParserError
      {}
    end

    def self.save_cache(cache)
      FileUtils.mkdir_p(File.dirname(CACHE_PATH))
      File.write(CACHE_PATH, JSON.pretty_generate(cache))
    end

    Citations = load_cache

    def initialize(tag_name, params, tokens)
      super
      splitted = params.split(" ").map(&:strip)
      @scholar_id = splitted[0]
      @article_id = splitted[1]

      puts "Invalid scholar_id provided" if @scholar_id.nil? || @scholar_id.empty?
      puts "Invalid article_id provided" if @article_id.nil? || @article_id.empty?
    end

    def render(context)
      scholar_id = context[@scholar_id.to_s.strip] || @scholar_id
      article_id = context[@article_id.to_s.strip] || @article_id
      cache_key = "#{scholar_id}:#{article_id}"

      if GoogleScholarCitationsTag::Citations.key?(cache_key)
        return GoogleScholarCitationsTag::Citations[cache_key].to_s
      end

      article_url = "https://scholar.google.com/citations?view_op=view_citation&hl=en&user=#{scholar_id}&citation_for_view=#{scholar_id}:#{article_id}"

      begin
        sleep(rand(2.0..4.5))

        doc = Nokogiri::HTML(
          URI.open(
            article_url,
            "User-Agent" => USER_AGENT,
            "Accept-Language" => "en-US,en;q=0.9"
          )
        )

        raw_count = 0
        description_meta = doc.css('meta[name="description"]')
        og_description_meta = doc.css('meta[property="og:description"]')

        meta_content = if !description_meta.empty?
          description_meta[0]["content"]
        elsif !og_description_meta.empty?
          og_description_meta[0]["content"]
        end

        if meta_content && (matches = meta_content.match(/Cited by (\d[\d,]*)/))
          raw_count = matches[1].gsub(",", "").to_i
        end

        formatted = Helpers.number_to_human(
          raw_count,
          format: "%n%u",
          precision: 2,
          units: { thousand: "K", million: "M", billion: "B" }
        )

        GoogleScholarCitationsTag::Citations[cache_key] = formatted
        GoogleScholarCitationsTag.save_cache(GoogleScholarCitationsTag::Citations)
        formatted.to_s
      rescue StandardError => e
        puts "Error fetching citation count for #{article_id} in #{article_url}: #{e.class} - #{e.message}"
        GoogleScholarCitationsTag::Citations[cache_key] || "N/A"
      end
    end
  end
end

Liquid::Template.register_tag("google_scholar_citations", Jekyll::GoogleScholarCitationsTag)