import Foundation
import RecipeKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Reads a messy social caption into a clean recipe with Apple's on-device AI (iOS 26+).
/// Returns nil when the AI isn't there, so the built-in caption parser takes over.
enum RecipeAI {
    static var refiner: RecipeImporter.Refiner? {
        guard !ProcessInfo.processInfo.arguments.contains("-UITests") else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            return { caption in await read(caption) }
        }
        #endif
        return nil
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    @Generable
    struct ReadRecipe {
        @Guide(description: "Short dish name in title case, no emojis or hashtags")
        var title: String
        @Guide(description: "How many people it serves, 0 if not mentioned")
        var servings: Int
        @Guide(description: "Prep time in minutes, 0 if not mentioned")
        var prepMinutes: Int
        @Guide(description: "Cook time in minutes, 0 if not mentioned")
        var cookMinutes: Int
        @Guide(description: "Ingredient groups, in order, like the caption's own parts ('For the sauce', 'For the bread'). Only make a group the caption clearly names; put everything else in one group with an empty title first.")
        var groups: [Group]
        @Guide(description: "The cooking steps in order, one clear sentence or two each, without numbers")
        var steps: [String]
    }

    @available(iOS 26.0, *)
    @Generable
    struct Group {
        @Guide(description: "Sub-heading like 'For the sauce', or empty")
        var title: String
        @Guide(description: "One ingredient per line, written like '200 g flour' or '2 cloves garlic, minced'")
        var lines: [String]
    }

    @available(iOS 26.0, *)
    private static func read(_ caption: String) async -> RecipeDraft? {
        let session = LanguageModelSession(instructions: """
            You turn social media recipe captions into clean recipes. Use only what the caption says. \
            Keep amounts and units exactly as written. Skip hashtags, links and calls to follow or save.
            """)
        do {
            let answer = try await session.respond(to: String(caption.prefix(6000)), generating: ReadRecipe.self)
            let read = answer.content
            let sections = read.groups.map { group in
                IngredientSection(
                    title: group.title.isEmpty ? nil : group.title,
                    items: group.lines.compactMap(IngredientParser.parse)
                )
            }.filter { !$0.items.isEmpty }
            let draft = RecipeDraft(
                title: read.title,
                servings: read.servings > 0 ? read.servings : nil,
                prepMinutes: read.prepMinutes > 0 ? read.prepMinutes : nil,
                cookMinutes: read.cookMinutes > 0 ? read.cookMinutes : nil,
                sections: sections,
                steps: read.steps.filter { !$0.isEmpty }
            )
            return draft.isEmpty ? nil : draft
        } catch {
            return nil
        }
    }

    // MARK: Names

    @available(iOS 26.0, *)
    @Generable
    struct DishName {
        @Guide(description: "What the dish is, 2 to 6 words, like 'Creamy garlic chicken pasta'. Name the main ingredient and the kind of dish. No hype, emojis or hashtags")
        var name: String
    }
    #endif

    /// A name you can search for, from the caption and the ingredients. Nil without on-device AI.
    static func name(for recipe: Recipe) async -> String? {
        guard refiner != nil else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session = LanguageModelSession(instructions: "You name recipes so people can find them back. Use only the dish that is really described.")
            let ingredients = recipe.ingredients.prefix(15).map(\.name).joined(separator: ", ")
            let answer = try? await session.respond(to: "Ingredients: \(ingredients)\n\nPost: \(recipe.caption.prefix(1500))", generating: DishName.self)
            let name = CaptionParser.cleanTitle(answer?.content.name ?? "")
            return (3...60).contains(name.count) ? name : nil
        }
        #endif
        return nil
    }

    // MARK: Dutch shop names

    /// Names every ingredient the way a Belgian or Dutch supermarket label does, using the whole recipe as context
    /// ("garlic sauce" is looksaus, not look). Nil when the on-device AI isn't there; the caller then falls back
    /// to Apple's translator.
    static var dutchNamer: ((Recipe) async -> [UUID: String])? {
        guard !ProcessInfo.processInfo.arguments.contains("-UITests") else { return nil }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            return { recipe in await dutchNames(for: recipe) }
        }
        #endif
        return nil
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    @Generable
    struct DutchList {
        @Guide(description: "One entry per numbered ingredient, in the same order")
        var items: [DutchItem]
    }

    @available(iOS 26.0, *)
    @Generable
    struct DutchItem {
        @Guide(description: "The ingredient's number from the list")
        var number: Int
        @Guide(description: "The Dutch name as printed on the product or shelf label, without amount, unit or preparation words")
        var dutch: String
    }

    @available(iOS 26.0, *)
    private static func dutchNames(for recipe: Recipe) async -> [UUID: String] {
        let items = recipe.allIngredients
        guard !items.isEmpty else { return [:] }
        var result: [UUID: String] = [:]
        // Small batches keep answers short and reliable on the phone's model.
        for start in stride(from: 0, to: items.count, by: 20) {
            let batch = Array(items[start..<min(start + 20, items.count)])
            let list = batch.enumerated().map { index, item in "\(index + 1). \(item.original)" }.joined(separator: "\n")
            let session = LanguageModelSession(instructions: """
                You help someone in Belgium shop for a recipe in Dutch-speaking supermarkets (Delhaize, Colruyt, \
                Albert Heijn). For each numbered ingredient, give the name they will find on the label or shelf, \
                in Dutch as used in Flanders. Use the recipe for context: a sauce stays a sauce, "spring onion" is \
                lente-ui, "heavy cream" is slagroom, "cilantro" is koriander, "all-purpose flour" is bloem. \
                Keep names shops use as they are (mozzarella, feta, sriracha, gochujang). Plural when the amount \
                is more than one. Leave out amounts, units and words like chopped, sliced or fresh.
                """)
            do {
                let answer = try await session.respond(
                    to: "Recipe: \(recipe.title)\n\nIngredients:\n\(list)",
                    generating: DutchList.self,
                    options: GenerationOptions(sampling: .greedy)
                )
                for entry in answer.content.items where (1...batch.count).contains(entry.number) {
                    let item = batch[entry.number - 1]
                    if let name = DutchNames.clean(entry.dutch, english: item.name) { result[item.id] = name }
                }
            } catch {
                continue
            }
        }
        return result
    }
    #endif
}
