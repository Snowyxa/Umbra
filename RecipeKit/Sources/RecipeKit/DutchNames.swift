import Foundation

/// Dutch shop names for ingredients, the words you see on labels in Belgian and Dutch supermarkets.
/// Works offline. Unknown names return nil, so the app can fall back to Apple's translator.
public enum DutchNames {
    /// A quick offline answer for common ingredients. Only when the whole name is known (after dropping
    /// words like "fresh" or "chopped"): "garlic sauce" gives nil, never "knoflook".
    /// The real names come from the on-device AI (see `clean`); this list is the backup when there's no AI.
    public static func translate(_ name: String, plural: Bool? = nil) -> String? {
        let words = normalize(name)
        guard !words.isEmpty, let hit = lookup(words.joined(separator: " ")) else { return nil }
        let wantsPlural = plural ?? isPlural(words.last ?? "")
        return pick(hit.value, plural: wantsPlural || hit.wasPlural)
    }

    /// Tidies an answer from the AI or a translator into a shop name: no amounts, quotes or trailing dots,
    /// lowercase unless it's a name like "Parmezaanse kaas". Nil when nothing usable is left.
    public static func clean(_ answer: String, english: String) -> String? {
        var text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’.,;:-–*•"))
        // Drop a leading amount the model may have copied ("2 el sojasaus" → "sojasaus").
        let units: Set<String> = ["g", "gr", "gram", "kg", "ml", "cl", "dl", "l", "el", "tl", "kl", "eetlepel", "eetlepels",
                                  "theelepel", "theelepels", "kopje", "kopjes", "snufje", "teentje", "teentjes", "stuk", "stuks"]
        var words = text.split(separator: " ").map(String.init)
        while let first = words.first, first.rangeOfCharacter(from: .decimalDigits) != nil || units.contains(first.lowercased()) {
            words.removeFirst()
        }
        text = words.joined(separator: " ")
        guard !text.isEmpty, text.count <= 40, text.rangeOfCharacter(from: .letters) != nil, !text.contains("\n") else { return nil }
        // Keep capitals only when the model meant a name (Griekse, Parmezaanse); otherwise lowercase like a list.
        if let first = text.first, first.isUppercase, text.split(separator: " ").count == 1 { text = text.lowercased() }
        return text
    }

    /// Lowercase words without punctuation or brackets.
    static func normalize(_ name: String) -> [String] {
        var text = name.lowercased()
        if let open = text.firstIndex(of: "(") { text = String(text[..<open]) }
        text = text.replacingOccurrences(of: "-", with: " ")
        text = text.replacingOccurrences(of: "’", with: "'")
        return text.components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty && !skipped.contains($0) }
    }

    /// Words that only describe how much or how it's cut.
    static let skipped: Set<String> = [
        "fresh", "freshly", "large", "small", "medium", "big", "chopped", "diced", "minced", "sliced", "grated",
        "finely", "roughly", "thinly", "cold", "warm", "ripe", "of", "a", "an", "the", "some", "few", "good", "quality",
        "organic", "packed", "heaped", "level", "about", "approx", "approximately", "optional", "peeled", "halved",
        "quartered", "crushed", "cubed", "shredded", "julienned", "rinsed", "drained", "softened", "melted", "beaten",
        "whisked", "sifted", "toasted", "trimmed", "pitted", "deseeded", "seeded", "cut", "into", "pieces", "piece",
        "chunks", "cubes", "strips", "wedges", "rings", "plus", "extra", "more", "for", "to", "taste", "serve", "serving",
        "garnish", "or", "handful", "pinch", "dash", "splash", "bunch", "sprig", "sprigs", "stalk", "stalks", "head",
        "heads", "can", "cans", "tin", "tins", "jar", "pack", "packet", "bag", "box", "block", "stick", "sticks"
    ]

    /// Looks a phrase up, as written and as singular.
    static func lookup(_ phrase: String) -> (value: String, wasPlural: Bool)? {
        if let value = table[phrase] { return (value, false) }
        var words = phrase.split(separator: " ").map(String.init)
        guard let last = words.last else { return nil }
        let single = Highlighter.singular(last)
        if single != last {
            words[words.count - 1] = single
            if let value = table[words.joined(separator: " ")] { return (value, true) }
        }
        return nil
    }

    static func isPlural(_ word: String) -> Bool { Highlighter.singular(word) != word }

    /// "ui|uien" → "ui" or "uien".
    static func pick(_ value: String, plural: Bool) -> String {
        let parts = value.split(separator: "|").map(String.init)
        return plural && parts.count > 1 ? parts[1] : parts[0]
    }

    /// English (singular) → Dutch. "singular|plural" when the plural differs.
    static let table: [String: String] = [
        // Vegetables
        "onion": "ui|uien", "red onion": "rode ui|rode uien", "white onion": "witte ui|witte uien",
        "yellow onion": "gele ui|gele uien", "brown onion": "gele ui|gele uien", "sweet onion": "zoete ui|zoete uien",
        "spring onion": "lente-ui|lente-uitjes", "green onion": "lente-ui|lente-uitjes", "scallion": "lente-ui|lente-uitjes",
        "shallot": "sjalot|sjalotten", "garlic": "knoflook", "garlic clove": "teentje knoflook|teentjes knoflook",
        "leek": "prei", "carrot": "wortel|wortelen", "celery": "selder (selderij)", "celery stalk": "selderstengel|selderstengels",
        "celeriac": "knolselder", "potato": "aardappel|aardappelen", "baby potato": "krieltje|krieltjes",
        "sweet potato": "zoete aardappel|zoete aardappelen", "tomato": "tomaat|tomaten",
        "cherry tomato": "kerstomaat|kerstomaten", "sun dried tomato": "zongedroogde tomaat|zongedroogde tomaten",
        "bell pepper": "paprika|paprika's", "red bell pepper": "rode paprika|rode paprika's",
        "green bell pepper": "groene paprika|groene paprika's", "yellow bell pepper": "gele paprika|gele paprika's",
        "red pepper": "rode paprika|rode paprika's", "green pepper": "groene paprika|groene paprika's",
        "capsicum": "paprika|paprika's", "chili": "chilipeper|chilipepers", "chilli": "chilipeper|chilipepers",
        "chili pepper": "chilipeper|chilipepers", "red chili": "rode peper|rode pepers", "green chili": "groene peper|groene pepers",
        "jalapeno": "jalapeño|jalapeños", "zucchini": "courgette|courgettes", "courgette": "courgette|courgettes",
        "eggplant": "aubergine|aubergines", "aubergine": "aubergine|aubergines", "cucumber": "komkommer|komkommers",
        "spinach": "spinazie", "baby spinach": "jonge spinazie", "kale": "boerenkool", "lettuce": "sla",
        "romaine": "romaine sla", "iceberg lettuce": "ijsbergsla", "arugula": "rucola", "rocket": "rucola",
        "cabbage": "kool", "red cabbage": "rode kool", "white cabbage": "witte kool", "savoy cabbage": "savooiekool",
        "napa cabbage": "Chinese kool", "chinese cabbage": "Chinese kool", "bok choy": "paksoi", "pak choi": "paksoi",
        "brussels sprout": "spruitje|spruitjes", "broccoli": "broccoli", "broccolini": "bimi", "cauliflower": "bloemkool",
        "mushroom": "champignon|champignons", "button mushroom": "champignon|champignons",
        "chestnut mushroom": "kastanjechampignon|kastanjechampignons", "shiitake": "shiitake", "oyster mushroom": "oesterzwam|oesterzwammen",
        "portobello": "portobello", "green bean": "groene boon|groene boontjes", "string bean": "groene boon|groene boontjes",
        "pea": "erwt|erwten", "green pea": "erwt|erwten", "frozen pea": "diepvrieserwt|diepvrieserwten",
        "snow pea": "peultje|peultjes", "sugar snap": "suikererwt|suikererwten", "sugar snap pea": "suikererwt|suikererwten",
        "corn": "maïs", "sweetcorn": "maïs", "sweet corn": "maïs", "corn on the cob": "maïskolf|maïskolven",
        "asparagus": "asperge|asperges", "green asparagus": "groene asperge|groene asperges", "fennel": "venkel",
        "beetroot": "rode biet|rode bieten", "beet": "rode biet|rode bieten", "radish": "radijs|radijsjes",
        "turnip": "raap|rapen", "parsnip": "pastinaak|pastinaken", "pumpkin": "pompoen|pompoenen",
        "butternut squash": "butternut", "butternut": "butternut", "squash": "pompoen|pompoenen", "artichoke": "artisjok|artisjokken",
        "endive": "witloof", "chicory": "witloof", "watercress": "waterkers", "bean sprout": "taugé", "sprout": "spruitje|spruitjes",
        "avocado": "avocado|avocado's", "olive": "olijf|olijven", "black olive": "zwarte olijf|zwarte olijven",
        "green olive": "groene olijf|groene olijven", "kalamata olive": "kalamata-olijf|kalamata-olijven", "caper": "kappertje|kappertjes",
        "pickle": "augurk|augurken", "gherkin": "augurk|augurken", "ginger": "gember", "fresh ginger": "verse gember",
        "lemongrass": "citroengras", "horseradish": "mierikswortel",
        // Fruit
        "lemon": "citroen|citroenen", "lime": "limoen|limoenen", "orange": "sinaasappel|sinaasappels",
        "apple": "appel|appels", "green apple": "groene appel|groene appels", "pear": "peer|peren", "banana": "banaan|bananen",
        "strawberry": "aardbei|aardbeien", "blueberry": "blauwe bes|blauwe bessen", "raspberry": "framboos|frambozen",
        "blackberry": "braam|bramen", "cherry": "kers|kersen", "grape": "druif|druiven", "mango": "mango|mango's",
        "pineapple": "ananas", "peach": "perzik|perziken", "apricot": "abrikoos|abrikozen", "plum": "pruim|pruimen",
        "kiwi": "kiwi|kiwi's", "melon": "meloen|meloenen", "watermelon": "watermeloen", "pomegranate": "granaatappel|granaatappels",
        "pomegranate seed": "granaatappelpit|granaatappelpitjes", "passion fruit": "passievrucht|passievruchten",
        "coconut": "kokosnoot", "date": "dadel|dadels", "medjool date": "medjool dadel|medjool dadels", "fig": "vijg|vijgen",
        "raisin": "rozijn|rozijnen", "cranberry": "cranberry|cranberries", "dried cranberry": "gedroogde cranberry|gedroogde cranberries",
        "mixed berry": "bosvrucht|bosvruchten", "berry": "bes|bessen", "lemon juice": "citroensap", "lime juice": "limoensap",
        "orange juice": "sinaasappelsap", "lemon zest": "citroenrasp", "lime zest": "limoenrasp", "orange zest": "sinaasappelrasp",
        // Herbs and spices
        "parsley": "peterselie", "flat leaf parsley": "platte peterselie", "italian parsley": "platte peterselie",
        "cilantro": "koriander", "coriander": "koriander", "coriander leaf": "koriander", "basil": "basilicum",
        "basil leaf": "basilicumblaadje|basilicumblaadjes", "mint": "munt", "mint leaf": "muntblaadje|muntblaadjes",
        "dill": "dille", "chive": "bieslook", "thyme": "tijm", "rosemary": "rozemarijn", "sage": "salie",
        "oregano": "oregano", "dried oregano": "gedroogde oregano", "tarragon": "dragon", "bay leaf": "laurierblad|laurierblaadjes",
        "salt": "zout", "sea salt": "zeezout", "flaky salt": "zoutvlokken", "kosher salt": "grof zout", "coarse salt": "grof zout",
        "pepper": "peper", "black pepper": "zwarte peper", "white pepper": "witte peper", "salt and pepper": "zout en peper",
        "peppercorn": "peperkorrel|peperkorrels", "paprika": "paprikapoeder", "sweet paprika": "zoet paprikapoeder",
        "smoked paprika": "gerookt paprikapoeder", "cayenne": "cayennepeper", "cayenne pepper": "cayennepeper",
        "chili powder": "chilipoeder", "chili flake": "chilivlokken", "chilli flake": "chilivlokken",
        "red pepper flake": "chilivlokken", "crushed red pepper": "chilivlokken", "cumin": "komijn", "ground cumin": "gemalen komijn",
        "cumin seed": "komijnzaad", "coriander seed": "korianderzaad", "ground coriander": "gemalen koriander",
        "turmeric": "kurkuma", "cinnamon": "kaneel", "cinnamon stick": "kaneelstokje|kaneelstokjes", "nutmeg": "nootmuskaat",
        "clove": "kruidnagel|kruidnagels", "cardamom": "kardemom", "star anise": "steranijs", "allspice": "piment",
        "fennel seed": "venkelzaad", "mustard seed": "mosterdzaad", "curry powder": "kerriepoeder", "curry paste": "currypasta",
        "red curry paste": "rode currypasta", "green curry paste": "groene currypasta", "garam masala": "garam masala",
        "garlic powder": "knoflookpoeder", "onion powder": "uienpoeder", "ginger powder": "gemberpoeder",
        "ground ginger": "gemberpoeder", "italian seasoning": "Italiaanse kruiden", "mixed herb": "gemengde kruiden",
        "dried herb": "gedroogde kruiden", "herbes de provence": "Provençaalse kruiden", "za'atar": "za'atar", "sumac": "sumak",
        "saffron": "saffraan", "vanilla": "vanille", "vanilla extract": "vanille-extract", "vanilla bean": "vanillestokje|vanillestokjes",
        "vanilla sugar": "vanillesuiker",
        // Meat and fish
        "chicken": "kip", "chicken breast": "kipfilet|kipfilets", "chicken fillet": "kipfilet|kipfilets",
        "chicken thigh": "kippendij|kippendijen", "chicken thigh fillet": "kippendijfilet|kippendijfilets",
        "chicken leg": "kippenbout|kippenbouten", "chicken drumstick": "drumstick|drumsticks", "drumstick": "drumstick|drumsticks",
        "chicken wing": "kippenvleugel|kippenvleugels", "whole chicken": "hele kip", "turkey": "kalkoen",
        "turkey breast": "kalkoenfilet", "beef": "rundvlees", "ground beef": "rundergehakt", "minced beef": "rundergehakt",
        "beef mince": "rundergehakt", "lean ground beef": "mager rundergehakt", "ground pork": "varkensgehakt",
        "minced pork": "varkensgehakt", "pork mince": "varkensgehakt", "ground meat": "gehakt", "minced meat": "gehakt",
        "mince": "gehakt", "ground turkey": "kalkoengehakt", "ground chicken": "kippengehakt", "steak": "steak|steaks",
        "beef steak": "biefstuk|biefstukken", "sirloin": "entrecote", "ribeye": "ribeye", "flank steak": "flank steak",
        "stewing beef": "stoofvlees", "beef chuck": "stoofvlees", "pork": "varkensvlees", "pork chop": "varkenskotelet|varkenskoteletten",
        "pork tenderloin": "varkenshaasje", "pork loin": "varkensfilet", "pork belly": "buikspek", "pork shoulder": "varkensschouder",
        "bacon": "spek", "bacon strip": "reepje spek|reepjes spek", "pancetta": "pancetta", "lardon": "spekblokje|spekblokjes",
        "ham": "ham", "prosciutto": "rauwe ham", "chorizo": "chorizo", "sausage": "worst|worsten", "italian sausage": "Italiaanse worst|Italiaanse worsten",
        "salami": "salami", "lamb": "lamsvlees", "ground lamb": "lamsgehakt", "lamb chop": "lamskotelet|lamskoteletten", "veal": "kalfsvlees",
        "salmon": "zalm", "salmon fillet": "zalmfilet|zalmfilets", "smoked salmon": "gerookte zalm", "tuna": "tonijn",
        "canned tuna": "tonijn in blik", "cod": "kabeljauw", "white fish": "witvis", "haddock": "schelvis", "sea bass": "zeebaars",
        "trout": "forel", "mackerel": "makreel", "sardine": "sardine|sardientjes", "anchovy": "ansjovis", "shrimp": "garnaal|garnalen",
        "prawn": "garnaal|garnalen", "king prawn": "scampi", "tiger prawn": "tijgergarnaal|tijgergarnalen", "mussel": "mossel|mosselen",
        "squid": "inktvis", "calamari": "calamares", "scallop": "sint-jakobsvrucht|sint-jakobsvruchten", "crab": "krab",
        // Dairy and eggs
        "egg": "ei|eieren", "egg yolk": "eidooier|eidooiers", "yolk": "eidooier|eidooiers", "egg white": "eiwit|eiwitten",
        "milk": "melk", "whole milk": "volle melk", "skim milk": "magere melk", "semi skimmed milk": "halfvolle melk",
        "buttermilk": "karnemelk", "butter": "boter", "unsalted butter": "ongezouten boter", "salted butter": "gezouten boter",
        "ghee": "ghee", "cream": "room", "heavy cream": "slagroom (room 35%)", "heavy whipping cream": "slagroom (room 35%)",
        "whipping cream": "slagroom (room 35%)", "double cream": "volle room", "single cream": "kookroom", "cooking cream": "kookroom",
        "light cream": "kookroom", "sour cream": "zure room", "creme fraiche": "crème fraîche", "crème fraîche": "crème fraîche",
        "yogurt": "yoghurt", "yoghurt": "yoghurt", "greek yogurt": "Griekse yoghurt", "greek yoghurt": "Griekse yoghurt",
        "plain yogurt": "natuuryoghurt", "skyr": "skyr", "quark": "platte kaas (kwark)", "cottage cheese": "cottage cheese",
        "cream cheese": "roomkaas", "cheese": "kaas", "grated cheese": "geraspte kaas", "shredded cheese": "geraspte kaas",
        "cheddar": "cheddar", "cheddar cheese": "cheddar", "mozzarella": "mozzarella", "fresh mozzarella": "mozzarella",
        "burrata": "burrata", "parmesan": "Parmezaanse kaas", "parmesan cheese": "Parmezaanse kaas", "parmigiano": "Parmezaanse kaas",
        "pecorino": "pecorino", "feta": "feta", "feta cheese": "feta", "goat cheese": "geitenkaas", "halloumi": "halloumi",
        "ricotta": "ricotta", "mascarpone": "mascarpone", "gouda": "goudse kaas", "gruyere": "gruyère", "emmental": "emmentaler",
        "blue cheese": "blauwe kaas", "brie": "brie", "condensed milk": "gecondenseerde melk", "evaporated milk": "koffiemelk",
        "almond milk": "amandelmelk", "oat milk": "havermelk", "soy milk": "sojamelk", "coconut milk": "kokosmelk",
        "coconut cream": "kokosroom", "plant based milk": "plantaardige melk",
        // Pantry
        "flour": "bloem", "all purpose flour": "bloem", "plain flour": "bloem", "white flour": "bloem",
        "self raising flour": "zelfrijzende bloem", "self rising flour": "zelfrijzende bloem", "bread flour": "broodbloem",
        "whole wheat flour": "volkorenmeel", "wholemeal flour": "volkorenmeel", "spelt flour": "speltmeel",
        "almond flour": "amandelmeel", "ground almond": "amandelmeel", "rice flour": "rijstmeel", "oat flour": "havermeel",
        "coconut flour": "kokosmeel", "cornstarch": "maïzena", "corn starch": "maïzena", "cornflour": "maïzena",
        "potato starch": "aardappelzetmeel", "semolina": "griesmeel", "baking powder": "bakpoeder", "baking soda": "zuiveringszout",
        "bicarbonate of soda": "zuiveringszout", "yeast": "gist", "dry yeast": "droge gist", "active dry yeast": "droge gist",
        "instant yeast": "droge gist", "fresh yeast": "verse gist", "gelatin": "gelatine", "gelatine": "gelatine",
        "sugar": "suiker", "white sugar": "kristalsuiker", "granulated sugar": "kristalsuiker", "caster sugar": "fijne kristalsuiker",
        "brown sugar": "bruine suiker", "light brown sugar": "lichtbruine basterdsuiker", "dark brown sugar": "donkerbruine basterdsuiker",
        "cane sugar": "rietsuiker", "coconut sugar": "kokosbloesemsuiker", "powdered sugar": "poedersuiker",
        "icing sugar": "poedersuiker", "confectioners sugar": "poedersuiker", "confectioners' sugar": "poedersuiker",
        "honey": "honing", "maple syrup": "ahornsiroop", "agave syrup": "agavesiroop", "golden syrup": "lichte siroop",
        "molasses": "melasse", "cocoa": "cacao", "cocoa powder": "cacaopoeder", "dark chocolate": "pure chocolade",
        "milk chocolate": "melkchocolade", "white chocolate": "witte chocolade", "chocolate": "chocolade",
        "chocolate chip": "chocoladedruppels", "chocolate chunk": "chocoladestukjes", "sprinkle": "hagelslag",
        "oat": "havermout", "rolled oat": "havermout", "oatmeal": "havermout", "granola": "granola", "muesli": "muesli",
        "rice": "rijst", "white rice": "witte rijst", "brown rice": "zilvervliesrijst", "basmati rice": "basmatirijst",
        "jasmine rice": "pandanrijst (jasmijnrijst)", "sushi rice": "sushirijst", "arborio rice": "risottorijst",
        "risotto rice": "risottorijst", "wild rice": "wilde rijst", "quinoa": "quinoa", "couscous": "couscous",
        "bulgur": "bulgur", "pearl barley": "parelgort", "pasta": "pasta", "spaghetti": "spaghetti", "penne": "penne",
        "fusilli": "fusilli", "rigatoni": "rigatoni", "linguine": "linguine", "tagliatelle": "tagliatelle", "lasagna sheet": "lasagnebladen",
        "lasagne sheet": "lasagnebladen", "macaroni": "macaroni", "orzo": "orzo", "gnocchi": "gnocchi", "noodle": "noedels",
        "egg noodle": "eiernoedels", "rice noodle": "rijstnoedels", "udon": "udon", "ramen noodle": "ramennoedels",
        "bread": "brood", "white bread": "wit brood", "sourdough": "zuurdesembrood", "baguette": "stokbrood",
        "pita": "pitabroodje|pitabroodjes", "pita bread": "pitabroodje|pitabroodjes", "naan": "naanbrood|naanbroden",
        "tortilla": "wrap|wraps", "flour tortilla": "wrap|wraps", "corn tortilla": "maïstortilla|maïstortilla's",
        "burger bun": "hamburgerbroodje|hamburgerbroodjes", "bun": "broodje|broodjes", "brioche bun": "briochebroodje|briochebroodjes",
        "breadcrumb": "paneermeel", "panko": "panko", "panko breadcrumb": "panko", "crouton": "croutons",
        "puff pastry": "bladerdeeg", "shortcrust pastry": "kruimeldeeg", "pie crust": "taartdeeg", "filo": "filodeeg", "phyllo": "filodeeg",
        "lentil": "linze|linzen", "red lentil": "rode linzen", "green lentil": "groene linzen", "chickpea": "kikkererwt|kikkererwten",
        "garbanzo bean": "kikkererwt|kikkererwten", "black bean": "zwarte boon|zwarte bonen", "kidney bean": "kidneyboon|kidneybonen",
        "white bean": "witte boon|witte bonen", "cannellini bean": "cannellinibonen", "butter bean": "boterboon|boterbonen",
        "edamame": "edamame", "tofu": "tofu", "firm tofu": "stevige tofu", "tempeh": "tempeh",
        "tomato paste": "tomatenpuree (geconcentreerd)", "tomato puree": "passata", "passata": "passata",
        "tomato sauce": "tomatensaus", "canned tomato": "tomaten in blik", "diced tomato": "tomatenblokjes",
        "chopped tomato": "tomatenblokjes", "crushed tomato": "gepelde tomaten (geplet)", "whole peeled tomato": "gepelde tomaten",
        "peeled tomato": "gepelde tomaten", "san marzano tomato": "San Marzano-tomaten",
        "stock": "bouillon", "broth": "bouillon", "chicken stock": "kippenbouillon", "chicken broth": "kippenbouillon",
        "beef stock": "runderbouillon", "beef broth": "runderbouillon", "vegetable stock": "groentebouillon",
        "vegetable broth": "groentebouillon", "stock cube": "bouillonblokje|bouillonblokjes", "bouillon cube": "bouillonblokje|bouillonblokjes",
        "oil": "olie", "olive oil": "olijfolie", "extra virgin olive oil": "extra vierge olijfolie", "vegetable oil": "plantaardige olie",
        "sunflower oil": "zonnebloemolie", "canola oil": "koolzaadolie", "rapeseed oil": "koolzaadolie", "coconut oil": "kokosolie",
        "sesame oil": "sesamolie", "toasted sesame oil": "geroosterde sesamolie", "avocado oil": "avocado-olie",
        "neutral oil": "neutrale olie", "frying oil": "frituurolie", "cooking spray": "bakspray",
        "vinegar": "azijn", "white vinegar": "witte azijn", "white wine vinegar": "witte wijnazijn", "red wine vinegar": "rode wijnazijn",
        "apple cider vinegar": "appelciderazijn", "cider vinegar": "appelciderazijn", "balsamic vinegar": "balsamicoazijn",
        "balsamic": "balsamicoazijn", "rice vinegar": "rijstazijn", "rice wine vinegar": "rijstazijn",
        "soy sauce": "sojasaus", "light soy sauce": "lichte sojasaus", "dark soy sauce": "donkere sojasaus", "tamari": "tamari",
        "fish sauce": "vissaus", "oyster sauce": "oestersaus", "hoisin sauce": "hoisinsaus", "hoisin": "hoisinsaus",
        "teriyaki sauce": "teriyakisaus", "sriracha": "sriracha", "hot sauce": "pikante saus", "chili sauce": "chilisaus",
        "sweet chili sauce": "zoete chilisaus", "gochujang": "gochujang", "miso": "miso", "miso paste": "misopasta",
        "mirin": "mirin", "sake": "sake", "worcestershire sauce": "worcestershiresaus", "bbq sauce": "barbecuesaus",
        "barbecue sauce": "barbecuesaus", "ketchup": "ketchup", "mayonnaise": "mayonaise", "mayo": "mayonaise",
        "kewpie mayo": "Japanse mayonaise", "mustard": "mosterd", "dijon mustard": "dijonmosterd", "dijon": "dijonmosterd",
        "whole grain mustard": "grove mosterd", "wholegrain mustard": "grove mosterd", "pesto": "pesto", "harissa": "harissa",
        "tahini": "tahin", "hummus": "hummus", "peanut butter": "pindakaas", "almond butter": "amandelpasta", "jam": "confituur",
        "nutella": "Nutella", "salsa": "salsa", "liquid smoke": "liquid smoke",
        // Nuts and seeds
        "almond": "amandel|amandelen", "sliced almond": "amandelschilfers", "flaked almond": "amandelschilfers",
        "walnut": "walnoot|walnoten", "hazelnut": "hazelnoot|hazelnoten", "cashew": "cashewnoot|cashewnoten",
        "pecan": "pecannoot|pecannoten", "pistachio": "pistachenoot|pistachenoten", "peanut": "pinda|pinda's",
        "pine nut": "pijnboompitten", "macadamia": "macadamianoot|macadamianoten", "mixed nut": "gemengde noten", "nut": "noot|noten",
        "sesame seed": "sesamzaad", "white sesame seed": "wit sesamzaad", "black sesame seed": "zwart sesamzaad",
        "sunflower seed": "zonnebloempitten", "pumpkin seed": "pompoenpitten", "chia seed": "chiazaad",
        "flaxseed": "lijnzaad", "linseed": "lijnzaad", "hemp seed": "hennepzaad", "desiccated coconut": "kokosrasp",
        "shredded coconut": "kokosrasp", "coconut flake": "kokosvlokken",
        // Drinks and other
        "water": "water", "cold water": "koud water", "warm water": "lauw water", "hot water": "heet water",
        "boiling water": "kokend water", "ice": "ijs", "ice cube": "ijsblokje|ijsblokjes", "white wine": "witte wijn",
        "red wine": "rode wijn", "dry white wine": "droge witte wijn", "beer": "bier", "espresso": "espresso", "coffee": "koffie",
        "instant coffee": "oploskoffie", "matcha": "matcha", "protein powder": "eiwitpoeder (proteïnepoeder)",
        "whey protein": "wei-eiwit (whey)", "nutritional yeast": "edelgistvlokken", "breadcrumbs": "paneermeel"
    ]
}
