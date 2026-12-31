require "json"
require "minitest/autorun"
require "nokogiri"

class JsonLdTest < Minitest::Test
  SITE_DIR = File.expand_path("../_site", __dir__)

  def test_all_json_ld_blocks_are_valid_json
    each_html_file do |path|
      blocks = json_ld_blocks(path)
      assert_equal 1, blocks.size, "#{path} should contain exactly one JSON-LD block"

      blocks.each_with_index do |block, index|
        JSON.parse(block)
      rescue JSON::ParserError => e
        flunk "#{path} JSON-LD block #{index + 1} is invalid: #{e.message}"
      end
    end
  end

  def test_home_page_graph_describes_site_person_and_blog
    graph = graph_for("index.html")

    assert_graph_type graph, "WebSite"
    assert_graph_type graph, "Person"
    assert_graph_type graph, "CollectionPage"
    assert_graph_type graph, "Blog"

    website = graph.find { |node| node["@type"] == "WebSite" }
    person = graph.find { |node| node["@type"] == "Person" }
    collection_page = graph.find { |node| node["@type"] == "CollectionPage" }
    blog = graph.find { |node| node["@type"] == "Blog" }

    assert_equal "https://jeho.page/assets/img/home-og.jpg", website.dig("image", "url")
    assert_equal 1200, website.dig("image", "width")
    assert_equal 630, website.dig("image", "height")
    assert_equal "https://jeho.page/assets/img/rootone.jpg", person.dig("image", "url")
    assert_equal({ "@id" => "https://jeho.page/#website-image" }, collection_page["primaryImageOfPage"])
    assert_equal({ "@id" => "https://jeho.page/#website-image" }, blog["image"])
  end

  def test_about_page_graph_describes_profile_and_visible_apps
    graph = graph_for("about/index.html")

    assert_graph_type graph, "ProfilePage"
    assert_graph_type graph, "BreadcrumbList"
    apps = graph.select { |node| %w[SoftwareApplication MobileApplication WebApplication].include?(node["@type"]) }
    html = File.read(File.join(SITE_DIR, "about/index.html"))
    refute_match(/어썸블로그|인앱택스|awesomeblogs\.jeho\.page|tax\.jeho\.page/, html)
    page = Nokogiri::HTML(html)
    cards = page.css("#developer-projects .developer-project-card")
    refute_empty cards
    assert_empty page.css("#developer-projects [aria-current=true]")
    assert_equal cards.map { |card| card.at_css("h3").text }, apps.map { |app| app.fetch("name") }
    cards.zip(apps).each do |card, app|
      assert_equal "https://jeho.page/#software-#{card['id'].delete_prefix('project-')}", app.fetch("@id")
      assert_equal app.fetch("description"), card.at_css("p").text
      assert_equal app.fetch("url").split("?").first, card.at_css("a")["href"].split("?").first
      if (image = card.at_css("img"))
        assert_equal app.dig("image", "url"), "https://jeho.page#{image['src']}"
        assert File.file?(File.join(SITE_DIR, image["src"]))
      else
        assert_nil app["image"]
      end
    end
    assert_equal "https://activeholders.com?utm_source=jehopage&utm_medium=blog&utm_campaign=v3", page.at_css("#about-activeholders-app")["href"]
    assert_equal "https://apps.apple.com/kr/app/moza-editor/id6757701471?ct=jehopage_blog", page.at_css("#project-moza a")["href"]
  end

  def test_post_graph_describes_blog_post_and_breadcrumb
    graph = graph_for("essay/2026/06/09/coffee-holdings.html")

    assert_graph_type graph, "WebPage"
    assert_graph_type graph, "Blog"
    assert_graph_type graph, "BlogPosting"
    assert_graph_type graph, "BreadcrumbList"

    posting = graph.find { |node| node["@type"] == "BlogPosting" }
    assert_equal({ "@id" => "https://jeho.page/#person" }, posting["author"])
    assert_equal({ "@id" => "https://jeho.page/#person" }, posting["publisher"])
  end

  private

  def each_html_file(&block)
    flunk "_site 디렉터리가 없습니다. 먼저 `bundle exec jekyll build` 를 실행하세요." unless File.directory?(SITE_DIR)

    Dir.glob(File.join(SITE_DIR, "**/*.html"), &block)
  end

  def graph_for(relative_path)
    path = File.join(SITE_DIR, relative_path)
    blocks = json_ld_blocks(path).map { |block| JSON.parse(block) }
    graph_block = blocks.find { |block| block.is_a?(Hash) && block["@graph"].is_a?(Array) }

    assert graph_block, "#{relative_path} does not contain @graph JSON-LD"

    graph_block["@graph"]
  end

  def json_ld_blocks(path)
    File.read(path).scan(%r{<script[^>]+type="application/ld\+json"[^>]*>(.*?)</script>}mi).flatten.map(&:strip)
  end

  def assert_graph_type(graph, type)
    assert graph.any? { |node| node["@type"] == type }, "Expected @graph to include #{type}"
  end
end
