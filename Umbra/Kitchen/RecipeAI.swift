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
    #endif
}
