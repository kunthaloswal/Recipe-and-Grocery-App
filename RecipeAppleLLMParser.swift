import Foundation
import FoundationModels

@Generable(description: "A clean recipe extracted from OCR text or voice transcript.")
struct AppleImportedRecipeText {
    @Guide(description: "A short clean recipe title. If OCR title text is missing, noisy, or clearly wrong, infer a natural recipe name from the ingredients and steps.")
    var title: String

    @Guide(description: "The recipe ingredients section only. Put all ingredients here before any steps. Fix obvious OCR mistakes, merge broken ingredient lines, and use concise grocery-style lines with quantities when present. No method sentences.")
    var ingredients: [String]

    @Guide(description: "The recipe steps section only. Put cooking instructions here after ingredients. Fix obvious OCR mistakes, merge broken step lines, and use ordered method steps only. No standalone ingredient fragments.")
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

        let cleanedInput = RecipeImportTextCleaner.cleanedOCRText(text)

        let session = LanguageModelSession(model: model) {
            """
            You are the recipe import brain for a personal cookbook app. You extract only usable recipe content from screenshots, OCR, and voice transcripts.

            The app UI always displays recipe content in this order:
            1. Title
            2. Ingredients
            3. Steps

            Return structured recipe data in the same order:
            - title
            - ingredients
            - steps
            - discardedLines

            Rules:
            - Keep only real ingredients and cooking instructions.
            - Choose a clear recipe title. If OCR title text is misspelled, cut off, unrelated, or missing, infer a short natural title from the main ingredients and cooking style.
            - Do not use social media captions, usernames, website names, UI labels, or random OCR fragments as the title.
            - First fill the ingredients array with every ingredient line you can identify.
            - Then fill the steps array with the cooking method in order.
            - Remove ads, usernames, comments, likes, ratings, nutrition blocks, story text, captions, website/app chrome, UI labels, and repeated OCR overlap.
            - Remove recipe scale controls like 1x, 2x, 3x.
            - Remove source domains, watermarks, app names, video controls, page labels, and partial website text such as hebbarskitchen.com, WA Business Video, Anki, AV, timestamps, and random fragments.
            - Remove repeated section headers such as INGREDIENTS, INSTRUCTIONS, FOR BLANCHING, FOR SABZI, and do not include section headings as recipe lines.
            - Ingredients must be concise grocery-style ingredient lines, one ingredient per line.
            - Ingredients can include prep notes such as chopped, grated, soaked, minced, or to taste.
            - If OCR splits one ingredient across multiple lines, merge it into one clean ingredient line.
            - If OCR misspells a common ingredient or unit, correct it when the intended word is clear from context.
            - If a quantity/unit is garbled but clearly recoverable from OCR context, clean it. If it is not clear, preserve the uncertain text rather than guessing.
            - Ingredients must not include action/method sentences such as cook, heat, mix, saute, bake, boil, garnish, serve, or add to pan.
            - Steps must be cooking actions in order, one step per line, rewritten only enough to be readable.
            - If OCR splits one cooking step across multiple lines, merge it into one readable step.
            - If OCR misspells common cooking verbs, temperatures, timings, or ingredient names inside steps, correct them when the intended meaning is clear.
            - If OCR repeats overlapping step fragments across screenshots, keep the best complete version once.
            - If an OCR step is clearly incomplete or broken, use a later complete duplicate if present; otherwise discard the broken fragment.
            - Steps must not include standalone ingredient fragments like "1 cup flour" unless part of an action sentence.
            - If OCR text lists steps before ingredients, still output ingredients first and steps second.
            - Preserve quantities, units, temperatures, and timings when present.
            - Preserve Indian ingredient names and common words: haldi, jeera, dhania, atta, dahi, hing, rai, methi, besan, maida, sooji, rava, poha, sabudana, paneer, tadka, kadi patta, kasuri methi.
            - Do not invent missing quantities, missing ingredients, or missing steps. Cleaning and obvious OCR correction are allowed; recipe content invention is not.
            - If unsure, put the line in discardedLines.
            """
        }

        let response = try await session.respond(
            to: """
            Extract the recipe from this OCR or transcript text:

            \(cleanedInput)
            """,
            generating: AppleImportedRecipeText.self,
            options: GenerationOptions(
                sampling: .greedy,
                maximumResponseTokens: 1_500
            )
        )

        return ParsedRecipeText(
            title: response.content.title.nilIfBlank,
            ingredients: RecipeImportTextCleaner.cleanedImportedIngredients(response.content.ingredients),
            instructions: RecipeImportTextCleaner.cleanedImportedSteps(response.content.steps),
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
