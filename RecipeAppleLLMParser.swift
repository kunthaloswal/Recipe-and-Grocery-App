import Foundation
import FoundationModels

@Generable(description: "A clean recipe extracted from OCR text or voice transcript.")
struct AppleImportedRecipeText {
    @Guide(description: "Recipe title if present. Use a short recipe-style title only, otherwise an empty string.")
    var title: String

    @Guide(description: "Only shopping/cooking ingredient lines with quantities when present. No method sentences, story text, comments, ads, nutrition, or UI labels.")
    var ingredients: [String]

    @Guide(description: "Only cooking method steps in the correct order. No standalone ingredient fragments, ads, comments, nutrition, or UI labels.")
    var steps: [String]

    @Guide(description: "OCR or transcript lines discarded because they are not the title, ingredients, or steps.")
    var discardedLines: [String]
}

enum RecipeAppleLLMParser {
    static func parse(_ text: String) async throws -> ParsedRecipeText {
        let model = SystemLanguageModel.default
        guard model.isAvailable else {
            throw AppleLLMParserError.modelUnavailable(model.availability)
        }

        let session = LanguageModelSession(model: model) {
            """
            You are the recipe import brain for a personal cookbook app. You extract only usable recipe content from screenshots, OCR, and voice transcripts.

            Return structured recipe data only:
            - title
            - ingredients
            - steps
            - discardedLines

            Rules:
            - Keep only real ingredients and cooking instructions.
            - Remove ads, usernames, comments, likes, ratings, nutrition blocks, story text, captions, website/app chrome, UI labels, and repeated OCR overlap.
            - Ingredients must be concise grocery-style ingredient lines, ideally one ingredient per line.
            - Steps must be cooking actions in order, rewritten only enough to be readable.
            - Never put a cooking method sentence in ingredients.
            - Never put a standalone ingredient line in steps.
            - Preserve quantities, units, temperatures, and timings when present.
            - Preserve Indian ingredient names and common words: haldi, jeera, dhania, atta, dahi, hing, rai, methi, besan, maida, sooji, rava, poha, sabudana, paneer, tadka, kadi patta, kasuri methi.
            - Do not invent missing quantities or missing steps.
            - If unsure, put the line in discardedLines.
            """
        }

        let response = try await session.respond(
            to: """
            Extract the recipe from this OCR or transcript text:

            \(text)
            """,
            generating: AppleImportedRecipeText.self,
            options: GenerationOptions(
                sampling: .greedy,
                maximumResponseTokens: 1_500
            )
        )

        return ParsedRecipeText(
            title: response.content.title.nilIfBlank,
            ingredients: response.content.ingredients.cleanedRecipeLines(),
            instructions: response.content.steps.cleanedRecipeLines(),
            discardedLines: response.content.discardedLines.cleanedRecipeLines()
        )
    }
}

enum AppleLLMParserError: LocalizedError {
    case modelUnavailable(SystemLanguageModel.Availability)

    var errorDescription: String? {
        switch self {
        case .modelUnavailable(.available):
            return nil
        case .modelUnavailable(.unavailable(.appleIntelligenceNotEnabled)):
            return "Apple Intelligence is not enabled."
        case .modelUnavailable(.unavailable(.deviceNotEligible)):
            return "This device is not eligible for Apple Intelligence."
        case .modelUnavailable(.unavailable(.modelNotReady)):
            return "The on-device Apple Intelligence model is not ready yet."
        case .modelUnavailable(.unavailable):
            return "Apple Intelligence is unavailable."
        }
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private extension Array where Element == String {
    func cleanedRecipeLines() -> [String] {
        map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
