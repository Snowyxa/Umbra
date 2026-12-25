import XCTest
@testable import RecipeKit

/// Pages here are small hand-written stand-ins with the same shape as the real pages.
final class LinkResolverTests: XCTestCase {
    func testInstagramReel() {
        let link = LinkResolver.resolve("Look at this https://www.instagram.com/reel/AbC123xYz/?igsh=tracking123")
        XCTAssertEqual(link?.platform, .instagram)
        XCTAssertEqual(link?.id, "AbC123xYz")
        XCTAssertEqual(link?.url.absoluteString, "https://www.instagram.com/reel/AbC123xYz/")
        XCTAssertEqual(link?.embedURL?.absoluteString, "https://www.instagram.com/p/AbC123xYz/embed/captioned/")
        XCTAssertNil(link?.oEmbedURL)
    }

    func testInstagramPostAndReelsPlural() {
        XCTAssertEqual(LinkResolver.resolve("https://instagram.com/p/QwErTy9/")?.id, "QwErTy9")
        XCTAssertEqual(LinkResolver.resolve("https://www.instagram.com/reels/ZzZ999/")?.url.absoluteString, "https://www.instagram.com/reel/ZzZ999/")
        XCTAssertEqual(LinkResolver.resolve("https://www.instagram.com/tv/TvCode1/")?.id, "TvCode1")
    }

    func testInstagramProfileHasNoCode() {
        let link = LinkResolver.resolve("https://www.instagram.com/somecook/")
        XCTAssertEqual(link?.platform, .instagram)
        XCTAssertNil(link?.id)
        XCTAssertNil(link?.embedURL)
    }

    func testTikTok() {
        let link = LinkResolver.resolve("https://www.tiktok.com/@kitchen.kid/video/7312345678901234567?is_from_webapp=1")
        XCTAssertEqual(link?.platform, .tiktok)
        XCTAssertEqual(link?.id, "7312345678901234567")
        XCTAssertEqual(link?.oEmbedURL?.absoluteString,
                       "https://www.tiktok.com/oembed?url=https://www.tiktok.com/@kitchen.kid/video/7312345678901234567")
    }

    func testTikTokShortLink() {
        let link = LinkResolver.resolve("https://vm.tiktok.com/ZMabc123/")
        XCTAssertEqual(link?.platform, .tiktok)
        XCTAssertNotNil(link?.oEmbedURL)
    }

    func testYouTubeForms() {
        XCTAssertEqual(LinkResolver.resolve("https://www.youtube.com/watch?v=dQw4abcdEFG&t=10s")?.id, "dQw4abcdEFG")
        XCTAssertEqual(LinkResolver.resolve("https://youtube.com/shorts/Short123abc?feature=share")?.id, "Short123abc")
        XCTAssertEqual(LinkResolver.resolve("https://youtu.be/Be12345abcd?si=xyz")?.id, "Be12345abcd")
        XCTAssertEqual(LinkResolver.resolve("https://youtu.be/Be12345abcd")?.thumbnailURL?.absoluteString,
                       "https://i.ytimg.com/vi/Be12345abcd/hqdefault.jpg")
    }

    func testFacebookAndWeb() {
        XCTAssertEqual(LinkResolver.resolve("https://www.facebook.com/reel/123456")?.platform, .facebook)
        XCTAssertEqual(LinkResolver.resolve("https://fb.watch/abc/")?.platform, .facebook)
        XCTAssertEqual(LinkResolver.resolve("Try https://example-recipes.com/soup.")?.url.absoluteString, "https://example-recipes.com/soup")
        XCTAssertEqual(LinkResolver.resolve("https://example-recipes.com/soup")?.platform, .web)
    }

    func testLookalikeSitesAreOrdinaryPages() {
        XCTAssertEqual(LinkResolver.resolve("https://notinstagram.com/p/AbC123/")?.platform, .web)
        XCTAssertEqual(LinkResolver.resolve("https://mytiktok.com/@a/video/1")?.platform, .web)
        XCTAssertEqual(LinkResolver.resolve("https://m.youtube.com/watch?v=dQw4abcdEFG")?.platform, .youtube)
    }

    func testBareLinkWithoutScheme() {
        XCTAssertEqual(LinkResolver.resolve("instagram.com/reel/NoScheme1/")?.id, "NoScheme1")
    }

    func testNoLink() {
        XCTAssertNil(LinkResolver.resolve("just some words"))
        XCTAssertNil(LinkResolver.resolve(""))
    }
}

final class HTMLTextTests: XCTestCase {
    func testEntities() {
        XCTAssertEqual(HTMLText.decodeEntities("Mac &amp; cheese &#39;n&#x27; more &quot;yum&quot; &#128293;"), "Mac & cheese 'n' more \"yum\" 🔥")
        XCTAssertEqual(HTMLText.decodeEntities("R&D &unknown; stays"), "R&D &unknown; stays")
    }

    func testPlainText() {
        XCTAssertEqual(HTMLText.plainText("<p>Line one<br>Line <b>two</b></p><p></p><p>Three</p>"), "Line one\nLine two\n\nThree")
        XCTAssertEqual(HTMLText.plainText("A<script>var x = 1;</script>B"), "AB")
    }

    func testReplaceIsLiteralAndKeepsTheRest() {
        XCTAssertEqual(HTMLText.replace("🍋 a1b22c", #"\d+"#, "$0"), "🍋 a$0b$0c")
        XCTAssertEqual(HTMLText.replace("nothing here", #"\d+"#, ""), "nothing here")
    }

    func testMetaWithSignsInItsTextAndAfterABrokenTag() {
        let html = """
        <meta name="oops" content="x"">
        <META content='Fast > slow, "quoted"' name='description'>
        <meta property="og:title" content="">
        <meta property="og:title" content="Second try">
        """
        XCTAssertEqual(HTMLText.meta("description", in: html), "Fast > slow, \"quoted\"")
        XCTAssertEqual(HTMLText.meta("og:title", in: html), "Second try")
    }

    /// Tags that never close used to make the search start over from each of them.
    func testUnclosedMetaTagsAreReadOnce() {
        let start = Date()
        XCTAssertNil(HTMLText.meta("og:title", in: String(repeating: "<meta ", count: 50_000)))
        XCTAssertNil(HTMLText.meta("og:title", in: String(repeating: "<meta \"", count: 50_000)))
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    func testMetaInBothOrders() {
        let html = """
        <meta property="og:title" content="Sunny Shakshuka">
        <meta content="https://cdn.example.com/s.jpg" property="og:image" />
        <meta name="description" content='Eggs &amp; tomato'>
        """
        XCTAssertEqual(HTMLText.meta("og:title", in: html), "Sunny Shakshuka")
        XCTAssertEqual(HTMLText.meta("og:image", in: html), "https://cdn.example.com/s.jpg")
        XCTAssertEqual(HTMLText.meta("description", in: html), "Eggs & tomato")
        XCTAssertNil(HTMLText.meta("og:video", in: html))
    }

    func testJSONStringUnescapes() {
        let page = #"..."shortDescription":"Line 1\nLine 2 & \"quoted\"","other":1"#
        XCTAssertEqual(HTMLText.jsonString(after: "shortDescription", in: page), "Line 1\nLine 2 & \"quoted\"")
    }
}

final class ExtractorTests: XCTestCase {
    let instagramEmbed = """
    <html><body>
    <div class="Embed">
      <div class="Header"><a class="Avatar" href="#"><img src="https://cdn.example.com/avatar_kitchen.jpg" alt=""></a>
        <a class="Username" href="#"><span class="UsernameText">kitchen.kid</span></a></div>
      <a class="EmbeddedMedia"><img class="EmbeddedMediaImage" src="https://cdn.example.com/post.jpg?a=1&amp;b=2" alt=""></a>
      <div class="Caption"><a class="CaptionUsername" href="#">kitchen.kid</a><br />Garlic butter shrimp 🍤<br /><br />Ingredients:<br />- 300g shrimp<br />- 2 tbsp butter<br /><br />1. Melt the butter.<br />2. Add the shrimp &amp; cook 3 minutes.<div class="CaptionComments">View all comments</div></div>
    </div></body></html>
    """

    func testInstagramEmbed() {
        let post = InstagramEmbedExtractor.extract(instagramEmbed)
        XCTAssertEqual(post.username, "kitchen.kid")
        XCTAssertEqual(post.creatorName, "kitchen.kid")
        XCTAssertEqual(post.imageURL?.absoluteString, "https://cdn.example.com/post.jpg?a=1&b=2")
        XCTAssertEqual(post.avatarURL?.absoluteString, "https://cdn.example.com/avatar_kitchen.jpg")
        XCTAssertTrue(post.caption.hasPrefix("Garlic butter shrimp"), post.caption)
        XCTAssertTrue(post.caption.contains("Add the shrimp & cook 3 minutes."))
        XCTAssertFalse(post.caption.contains("View all comments"))
    }

    func testInstagramEmbedIntoDraft() {
        let draft = CaptionParser.parse(InstagramEmbedExtractor.extract(instagramEmbed).caption)
        XCTAssertEqual(draft.title, "Garlic butter shrimp")
        XCTAssertEqual(draft.ingredientCount, 2)
        XCTAssertEqual(draft.steps.count, 2)
    }

    func testInstagramEmptyPage() {
        let post = InstagramEmbedExtractor.extract("<html></html>")
        XCTAssertTrue(post.isEmpty)
        XCTAssertEqual(post.username, "")
    }

    func testTikTokOEmbed() {
        let json = """
        {"version":"1.0","type":"video","title":"Two minute mug cake 🍫 1 egg, 3 tbsp flour #baking",
         "author_url":"https://www.tiktok.com/@mugmaker","author_name":"Mug Maker","author_unique_id":"mugmaker",
         "thumbnail_url":"https://cdn.example.com/tt.jpg"}
        """
        let post = TikTokOEmbed.post(from: Data(json.utf8))
        XCTAssertEqual(post?.username, "mugmaker")
        XCTAssertEqual(post?.creatorName, "Mug Maker")
        XCTAssertEqual(post?.imageURL?.absoluteString, "https://cdn.example.com/tt.jpg")
        XCTAssertTrue(post?.caption.hasPrefix("Two minute mug cake") ?? false)
    }

    func testTikTokHandleFromAuthorURL() {
        let json = #"{"title":"Snack","author_url":"https://www.tiktok.com/@snackshack"}"#
        XCTAssertEqual(TikTokOEmbed.post(from: Data(json.utf8))?.username, "snackshack")
        XCTAssertEqual(TikTokOEmbed.post(from: Data(json.utf8))?.creatorName, "snackshack")
    }

    func testTikTokBadData() {
        XCTAssertNil(TikTokOEmbed.post(from: Data("not json".utf8)))
    }

    func testYouTubePage() {
        let html = """
        <html><head><meta property="og:title" content="One-Pan Lemon Orzo">
        <meta property="og:image" content="https://i.ytimg.com/vi/xyz/maxres.jpg"></head><body><script>
        var ytInitialPlayerResponse = {"videoDetails":{"videoId":"Orzo12345ab","title":"One-Pan Lemon Orzo","shortDescription":"Serves 2\\n\\nIngredients\\n200g orzo\\n1 lemon\\n\\nMethod\\n1. Toast the orzo.\\n2. Add stock \\u0026 lemon.","author":"Pan Club"},"microformat":{"ownerChannelName":"Pan Club","canonicalBaseUrl":"/@panclub"}};
        </script></body></html>
        """
        let post = YouTubeExtractor.extract(html, videoID: "Orzo12345ab")
        XCTAssertEqual(post.title, "One-Pan Lemon Orzo")
        XCTAssertEqual(post.creatorName, "Pan Club")
        XCTAssertEqual(post.username, "panclub")
        XCTAssertEqual(post.imageURL?.absoluteString, "https://i.ytimg.com/vi/Orzo12345ab/hqdefault.jpg")
        XCTAssertTrue(post.caption.contains("Add stock & lemon."))
        let draft = CaptionParser.parse(post.caption)
        XCTAssertEqual(draft.servings, 2)
        XCTAssertEqual(draft.ingredientCount, 2)
        XCTAssertEqual(draft.steps.count, 2)
    }

    func testOpenGraphFallback() {
        let html = """
        <html><head><title>Plain page title</title>
        <meta property="og:site_name" content="Weeknight Table">
        <meta property="og:description" content="A quick green curry.">
        <meta property="og:image" content="/images/curry.jpg"></head></html>
        """
        let post = OpenGraph.post(from: html, pageURL: URL(string: "https://www.weeknight.example/curry")!)
        XCTAssertEqual(post.title, "Plain page title")
        XCTAssertEqual(post.caption, "A quick green curry.")
        XCTAssertEqual(post.creatorName, "Weeknight Table")
        XCTAssertEqual(post.username, "weeknight.example")
        XCTAssertEqual(post.imageURL?.absoluteString, "https://www.weeknight.example/images/curry.jpg")
    }
}

final class JSONLDTests: XCTestCase {
    let graphPage = """
    <html><head>
    <script type="application/ld+json">{"@context":"https://schema.org","@type":"Organization","name":"Site"}</script>
    <script type="application/ld+json">
    {"@context":"https://schema.org","@graph":[
      {"@type":"WebPage","name":"Page"},
      {"@type":["Recipe","NewsArticle"],"name":"Smoky Black Bean Chili",
       "description":"Hearty &amp; quick.",
       "author":[{"@type":"Person","name":"Robin Field"}],
       "image":[{"@type":"ImageObject","url":"https://cdn.example.com/chili.jpg"}],
       "recipeYield":["6","6 bowls"],
       "prepTime":"PT15M","totalTime":"PT1H",
       "recipeIngredient":["2 cans black beans","1 onion, diced","2 tsp smoked paprika"],
       "recipeInstructions":[
         {"@type":"HowToSection","name":"Base","itemListElement":[
           {"@type":"HowToStep","text":"Soften the onion in oil."},
           {"@type":"HowToStep","text":"Add paprika and beans."}]},
         {"@type":"HowToStep","text":"Simmer for 30 minutes."}]}
    ]}
    </script></head></html>
    """

    func testGraphRecipe() throws {
        let result = try XCTUnwrap(JSONLDRecipeExtractor.extract(graphPage))
        XCTAssertEqual(result.draft.title, "Smoky Black Bean Chili")
        XCTAssertEqual(result.draft.servings, 6)
        XCTAssertEqual(result.draft.prepMinutes, 15)
        XCTAssertEqual(result.draft.cookMinutes, 45)
        XCTAssertEqual(result.draft.ingredientCount, 3)
        XCTAssertEqual(result.draft.steps, ["Soften the onion in oil.", "Add paprika and beans.", "Simmer for 30 minutes."])
        XCTAssertEqual(result.author, "Robin Field")
        XCTAssertEqual(result.description, "Hearty & quick.")
        XCTAssertEqual(result.imageURL?.absoluteString, "https://cdn.example.com/chili.jpg")
    }

    func testPlainRecipeWithStringFields() throws {
        let html = """
        <script type="application/ld+json">[{"@type":"Recipe","name":"Lemonade","recipeYield":4,
        "cookTime":"PT5M","author":"Juice Bar","image":"https://cdn.example.com/l.jpg",
        "recipeIngredient":["4 lemons","1 l water"],"recipeInstructions":"Squeeze the lemons.\\nMix with water."}]</script>
        """
        let result = try XCTUnwrap(JSONLDRecipeExtractor.extract(html))
        XCTAssertEqual(result.draft.servings, 4)
        XCTAssertEqual(result.draft.cookMinutes, 5)
        XCTAssertEqual(result.author, "Juice Bar")
        XCTAssertEqual(result.draft.steps, ["Squeeze the lemons.", "Mix with water."])
    }

    func testNoRecipe() {
        XCTAssertNil(JSONLDRecipeExtractor.extract("<html><script type=\"application/ld+json\">{\"@type\":\"Thing\"}</script></html>"))
        XCTAssertNil(JSONLDRecipeExtractor.extract("<html></html>"))
    }

    /// Numbers too big for an Int used to close the app.
    func testAbsurdNumbersAreIgnored() {
        XCTAssertNil(JSONLDRecipeExtractor.servings(1e300))
        XCTAssertNil(JSONLDRecipeExtractor.servings(Int.max))
        XCTAssertEqual(JSONLDRecipeExtractor.servings(4), 4)
        XCTAssertNil(JSONLDRecipeExtractor.duration("PT99999999999999999999999H"))
        XCTAssertNil(CaptionParser.findTimes(in: "Prep 99999999999999999999999 min").prep)
        XCTAssertNil(IngredientParser.parse("99999999999999999999999 cups flour")?.quantity)
        XCTAssertEqual(AmountFormatter.string(1e300), "1000000000000000")
    }

    func testTimesWithAndWithoutTheWordTime() {
        let times = CaptionParser.findTimes(in: "Prep time : 10 min, cook 1 h 20 min")
        XCTAssertEqual(times.prep, 10)
        XCTAssertEqual(times.cook, 80)
        XCTAssertNil(CaptionParser.findTimes(in: "prep" + String(repeating: " ", count: 5000) + "x").prep)
    }

    func testHugeRecipesAreCutOff() throws {
        let lines = Array(repeating: "\"1 egg\"", count: 1000).joined(separator: ",")
        let html = "<script type=\"application/ld+json\">{\"@type\":\"Recipe\",\"name\":\"Eggs\",\"recipeIngredient\":[" + lines
            + "],\"recipeInstructions\":[" + lines + "]}</script>"
        let draft = try XCTUnwrap(JSONLDRecipeExtractor.extract(html)).draft
        XCTAssertEqual(draft.ingredientCount, 300)
        XCTAssertEqual(draft.steps.count, 300)
    }

    func testDurations() {
        XCTAssertEqual(JSONLDRecipeExtractor.duration("PT1H30M"), 90)
        XCTAssertEqual(JSONLDRecipeExtractor.duration("PT45M"), 45)
        XCTAssertEqual(JSONLDRecipeExtractor.duration("P0DT2H"), 120)
        XCTAssertEqual(JSONLDRecipeExtractor.duration("P1DT0H"), 1440)
        XCTAssertNil(JSONLDRecipeExtractor.duration("PT0M"))
        XCTAssertNil(JSONLDRecipeExtractor.duration("45 minutes"))
        XCTAssertNil(JSONLDRecipeExtractor.duration(nil))
    }
}
