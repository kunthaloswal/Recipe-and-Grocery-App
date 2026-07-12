import SwiftUI
#if os(iOS)
import Speech
import AVFoundation
#endif

struct RecipeImportDraft: Identifiable {
    let id = UUID()
    let source: String
    let importStatus: RecipeImportStatus
    var title: String
    var ingredients: [String]
    var instructions: [String]
    var originalText: String
}

enum RecipeImportStatus {
    case appleIntelligenceUsed
    case appleIntelligenceNotUsed(reason: String)

    var title: String {
        switch self {
        case .appleIntelligenceUsed:
            return "LLM Used"
        case .appleIntelligenceNotUsed:
            return "LLM Not Used"
        }
    }

    var message: String {
        switch self {
        case .appleIntelligenceUsed:
            return "Apple Intelligence cleaned this recipe. Review it before filling the form."
        case .appleIntelligenceNotUsed(let reason):
            return "\(reason) Local cleanup was used instead so you can still review the import."
        }
    }

    var systemImage: String {
        switch self {
        case .appleIntelligenceUsed:
            return "sparkles"
        case .appleIntelligenceNotUsed:
            return "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .appleIntelligenceUsed:
            return AppTheme.produce
        case .appleIntelligenceNotUsed:
            return AppTheme.tomato
        }
    }
}

struct AddRecipeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var recipeStore: RecipeStore
    @EnvironmentObject private var groceryStore: GroceryStore

    private let existingRecipe: Recipe?

    @State private var title: String
    @State private var ingredientsText: String
    @State private var instructionsText: String
    @State private var tagsText: String
    @State private var showingScreenshotImport = false
    @State private var showingDictation = false
    @State private var pendingImportDraft: RecipeImportDraft?
    @State private var isPreparingImport = false
    @State private var importMessage: String?
    @State private var importAlertMessage: String?

    init(recipe: Recipe? = nil) {
        self.existingRecipe = recipe
        _title = State(initialValue: recipe?.title ?? "")
        _ingredientsText = State(initialValue: joinedMultilineText(recipe?.ingredients ?? []))
        _instructionsText = State(initialValue: joinedMultilineText(recipe?.instructions ?? []))
        _tagsText = State(initialValue: joinedMultilineText(recipe?.tags ?? []))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    inputHero
                    importPanel
                    recipeDetailsPanel
                    ingredientsPanel
                    instructionsPanel
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 22)
            }
            .background(AppTheme.background)
            .navigationTitle(existingRecipe == nil ? "Add Recipe" : "Edit Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheet(isPresented: $showingScreenshotImport) {
                RecipeScreenshotImportView { draft in
                    showImportReview(afterDismissalWith: draft)
                }
            }
            .sheet(isPresented: $showingDictation) {
#if os(iOS)
                RecipeDictationView { transcript in
                    prepareDictatedTextForReview(transcript)
                }
#else
                Text("Dictation is available on iPhone and iPad only.")
                    .padding()
#endif
            }
            .sheet(item: $pendingImportDraft) { draft in
                RecipeImportReviewView(draft: draft) { reviewedDraft in
                    applyReviewedDraft(reviewedDraft)
                    pendingImportDraft = nil
                }
            }
            .alert("Apple Intelligence Did Not Run", isPresented: Binding(
                get: { importAlertMessage != nil },
                set: { if !$0 { importAlertMessage = nil } }
            )) {
                Button("OK", role: .cancel) { importAlertMessage = nil }
            } message: {
                Text(importAlertMessage ?? "")
            }
        }
    }

    private var inputHero: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(AppTheme.accentSoft)

                    Image(systemName: existingRecipe == nil ? "book.pages" : "pencil.and.list.clipboard")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 4) {
                    SectionEyebrow(title: existingRecipe == nil ? "Recipe Capture" : "Recipe Polish")

                    Text(existingRecipe == nil ? "Add a recipe your way." : "Tune the details before saving.")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(AppTheme.ink)
                }
            }

            HStack(spacing: 8) {
                StatusPill(
                    title: saveStatusTitle,
                    systemImage: canSave ? "checkmark.circle.fill" : "circle.dashed",
                    tint: canSave ? AppTheme.produce : AppTheme.mutedInk
                )

                StatusPill(
                    title: "\(splitListText(ingredientsText).count) ingredients",
                    systemImage: "carrot",
                    tint: AppTheme.produce
                )

                StatusPill(
                    title: "\(splitListText(instructionsText).count) steps",
                    systemImage: "list.number",
                    tint: AppTheme.tomato
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var importPanel: some View {
        CompactInputCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Label("Import", systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.mutedInk)

                    Spacer(minLength: 8)

                    HStack(spacing: 8) {
                        Button {
                            showingScreenshotImport = true
                        } label: {
                            ImportMiniButton(title: "Screenshots", systemImage: "photo.on.rectangle.angled")
                        }

                        Button {
                            showingDictation = true
                        } label: {
                            ImportMiniButton(title: "Voice", systemImage: "mic")
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)

                importStatusView
            }
        }
    }

    @ViewBuilder
    private var importStatusView: some View {
        if isPreparingImport {
            HStack(spacing: 10) {
                ProgressView()
                    .tint(AppTheme.accent)

                Text("Apple Intelligence is cleaning the recipe...")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.mutedInk)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.softFill.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else if let importMessage {
            Label(importMessage, systemImage: importMessage.contains("used") ? "sparkles" : "exclamationmark.triangle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(importMessage.contains("used") ? AppTheme.produce : AppTheme.tomato)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.softFill.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var recipeDetailsPanel: some View {
        CompactInputCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    eyebrow: "Basics",
                    title: "Name and tag it",
                    subtitle: "Tags help the weekly planner recommend variety."
                )

                RecipeInputField(
                    title: "Recipe title",
                    placeholder: "Creamy tomato pasta",
                    text: $title
                )

                RecipeInputField(
                    title: "Tags",
                    placeholder: "Indian, quick, paneer",
                    text: $tagsText
                )
            }
        }
    }

    private var ingredientsPanel: some View {
        CompactInputCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    eyebrow: "Ingredients",
                    title: "Bulleted ingredients",
                    subtitle: "One line per item. Bullets are fine."
                )

                RecipeMultilineInput(
                    placeholder: "\(Character(UnicodeScalar(0x2022)!)) 8 oz pasta\n\(Character(UnicodeScalar(0x2022)!)) 2 cloves garlic\n\(Character(UnicodeScalar(0x2022)!)) 1 cup tomato sauce",
                    text: $ingredientsText,
                    minHeight: 118,
                    prefixStyle: .bullet
                )

                IngredientCategoryPreview(
                    ingredients: splitListText(ingredientsText),
                    categoryForIngredient: groceryStore.category(for:)
                )
            }
        }
    }

    private var instructionsPanel: some View {
        CompactInputCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    eyebrow: "Steps",
                    title: "Numbered cooking steps",
                    subtitle: "Each line becomes one step."
                )

                RecipeMultilineInput(
                    placeholder: "1. Cook the pasta until al dente.\n2. Warm oil and cook garlic.\n3. Toss with sauce and serve.",
                    text: $instructionsText,
                    minHeight: 132,
                    prefixStyle: .numbered
                )
            }
        }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var saveStatusTitle: String {
        canSave ? "Ready to save" : "Needs title"
    }

    private func save() {
        let recipe = Recipe(
            id: existingRecipe?.id ?? UUID(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            ingredients: splitListText(ingredientsText),
            instructions: splitListText(instructionsText),
            tags: splitListText(tagsText)
        )

        if existingRecipe == nil {
            recipeStore.add(recipe)
        } else {
            recipeStore.update(recipe)
        }

        dismiss()
    }

    private func prepareDictatedTextForReview(_ transcript: String) {
        prepareTextForReview(transcript, source: "Voice Dictation")
    }

    private func prepareTextForReview(_ text: String, source: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        isPreparingImport = true
        importMessage = nil

        Task {
            do {
                let parsedRecipe = try await RecipeAppleLLMParser.parse(text)
                let draft = RecipeImportDraft(
                    source: source,
                    importStatus: .appleIntelligenceUsed,
                    title: parsedRecipe.title ?? "",
                    ingredients: parsedRecipe.ingredients,
                    instructions: parsedRecipe.instructions,
                    originalText: text
                )

                await MainActor.run {
                    isPreparingImport = false
                    importMessage = "Apple Intelligence LLM was used to clean this recipe."
                    showImportReview(afterDismissalWith: draft)
                }
            } catch {
                await MainActor.run {
                    let message = appleIntelligenceFailureMessage(for: error)
                    let fallbackRecipe = RecipeTextParser.parse(text)
                    let draft = RecipeImportDraft(
                        source: source,
                        importStatus: .appleIntelligenceNotUsed(reason: message),
                        title: fallbackRecipe.title ?? "",
                        ingredients: fallbackRecipe.ingredients,
                        instructions: fallbackRecipe.instructions,
                        originalText: text
                    )

                    isPreparingImport = false
                    importMessage = "Apple Intelligence did not run. Local cleanup was used."
                    showImportReview(afterDismissalWith: draft)
                }
            }
        }
    }

    private func appleIntelligenceFailureMessage(for error: Error) -> String {
        let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        return "\(reason) The LLM did not run."
    }

    private func showImportReview(afterDismissalWith draft: RecipeImportDraft) {
        showingScreenshotImport = false
        showingDictation = false

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            pendingImportDraft = draft
        }
    }

    private func applyReviewedDraft(_ draft: RecipeImportDraft) {
        if !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = draft.title
        }

        if !draft.ingredients.isEmpty {
            ingredientsText = draft.ingredients.joined(separator: "\n")
        }

        if !draft.instructions.isEmpty {
            instructionsText = draft.instructions.joined(separator: "\n")
        }
    }
}

private struct ImportMiniButton: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))

            Text(title)
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(AppTheme.mutedInk)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(AppTheme.softFill.opacity(0.55), in: Capsule())
    }
}

private struct SectionHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            SectionEyebrow(title: eyebrow)

            Text(title)
                .font(.headline.weight(.heavy))
                .foregroundStyle(AppTheme.ink)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(AppTheme.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct CompactInputCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(AppTheme.separator.opacity(0.65), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.035), radius: 12, x: 0, y: 7)
    }
}

private struct StatusPill: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.bold))
            .foregroundStyle(AppTheme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(tint.opacity(0.16), in: Capsule())
    }
}

private struct RecipeInputField: View {
    let title: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.mutedInk)

            TextField(placeholder, text: $text)
                .font(.body.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
                .textInputAutocapitalization(.words)
                .padding(14)
                .background(AppTheme.softFill.opacity(0.62), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppTheme.separator.opacity(0.7), lineWidth: 1)
                )
        }
    }
}

private struct RecipeMultilineInput: View {
    enum PrefixStyle {
        case none
        case bullet
        case numbered
    }

    let placeholder: String
    @Binding var text: String
    let minHeight: CGFloat
    var prefixStyle: PrefixStyle = .none

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(placeholder)
                    .font(.body)
                    .foregroundStyle(AppTheme.mutedInk.opacity(0.62))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .allowsHitTesting(false)
            }

            TextEditor(text: formattedTextBinding)
                .font(.body)
                .foregroundStyle(AppTheme.ink)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: minHeight)
                .background(Color.clear)
        }
        .onAppear {
            text = formattedText(text)
        }
        .background(AppTheme.softFill.opacity(0.62), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AppTheme.separator.opacity(0.7), lineWidth: 1)
        )
    }

    private var formattedTextBinding: Binding<String> {
        Binding(
            get: { text },
            set: { text = formattedText($0) }
        )
    }

    private func formattedText(_ value: String) -> String {
        guard prefixStyle != .none else { return value }

        let lines = value.components(separatedBy: .newlines)
        var number = 1

        return lines.map { line in
            let cleaned = cleanInputPrefix(line)
            guard !cleaned.isEmpty else { return "" }

            switch prefixStyle {
            case .none:
                return cleaned
            case .bullet:
                return "\(Character(UnicodeScalar(0x2022)!)) \(cleaned)"
            case .numbered:
                defer { number += 1 }
                return "\(number). \(cleaned)"
            }
        }
        .joined(separator: "\n")
    }

    private func cleanInputPrefix(_ value: String) -> String {
        var item = value.trimmingCharacters(in: .whitespacesAndNewlines)

        while let first = item.first, inputListMarkerCharacters.contains(first) {
            item.removeFirst()
            item = item.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let parts = item.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let marker = parts.first, parts.count == 2 else {
            return item
        }

        let trimmedMarker = marker.trimmingCharacters(in: CharacterSet(charactersIn: ".:)"))
        if !trimmedMarker.isEmpty, trimmedMarker.allSatisfy(\.isNumber) {
            return String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return item
    }
}

private struct IngredientCategoryPreview: View {
    let ingredients: [String]
    let categoryForIngredient: (String) -> GroceryCategory

    var body: some View {
        if !ingredients.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ingredient Tags")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.mutedInk)

                ForEach(ingredients, id: \.self) { ingredient in
                    let category = categoryForIngredient(ingredient)

                    HStack(spacing: 8) {
                        Label(category.title, systemImage: category.icon)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(category.tint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(category.tint.opacity(0.14), in: Capsule())

                        Text(ingredient)
                            .font(.caption)
                            .foregroundStyle(AppTheme.ink)
                            .lineLimit(1)

                        Spacer()
                    }
                }
            }
        }
    }
}

private let inputListMarkerCharacters: Set<Character> = [
    "-",
    "*",
    Character(UnicodeScalar(0x2022)!),
    Character(UnicodeScalar(0x2013)!),
    Character(UnicodeScalar(0x2014)!)
]

private struct RecipeImportReviewView: View {
    @Environment(\.dismiss) private var dismiss

    let source: String
    let importStatus: RecipeImportStatus
    let originalText: String
    let onUseDraft: (RecipeImportDraft) -> Void

    @State private var title: String
    @State private var ingredientsText: String
    @State private var instructionsText: String

    init(draft: RecipeImportDraft, onUseDraft: @escaping (RecipeImportDraft) -> Void) {
        self.source = draft.source
        self.importStatus = draft.importStatus
        self.originalText = draft.originalText
        self.onUseDraft = onUseDraft
        _title = State(initialValue: draft.title)
        _ingredientsText = State(initialValue: draft.ingredients.joined(separator: "\n"))
        _instructionsText = State(initialValue: draft.instructions.joined(separator: "\n"))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: importStatus.systemImage)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(importStatus.tint)
                            .frame(width: 34, height: 34)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(importStatus.title)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(AppTheme.ink)

                            Text(importStatus.message)
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.mutedInk)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(importStatus.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                Section("Title") {
                    TextField("Recipe title", text: $title)
                }

                Section("Ingredients") {
                    TextEditor(text: $ingredientsText)
                        .frame(minHeight: 150)
                }

                Section("Instructions") {
                    TextEditor(text: $instructionsText)
                        .frame(minHeight: 170)
                }

                Section("Import Check") {
                    ForEach(reviewMessages, id: \.self) { message in
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(AppTheme.mutedInk)
                    }

                    if reviewMessages.isEmpty {
                        Label("Looks ready to use.", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(AppTheme.produce)
                    }
                }

                DisclosureGroup("Original \(source) Text") {
                    Text(originalText)
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedInk)
                        .textSelection(.enabled)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle("Review Import")
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Use Draft") {
                        onUseDraft(RecipeImportDraft(
                            source: source,
                            importStatus: importStatus,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            ingredients: splitListText(ingredientsText),
                            instructions: splitListText(instructionsText),
                            originalText: originalText
                        ))
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var reviewMessages: [String] {
        var messages: [String] = []
        let ingredients = splitListText(ingredientsText)
        let instructions = splitListText(instructionsText)

        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append("Add a recipe title.")
        }

        if ingredients.isEmpty {
            messages.append("No ingredients were detected.")
        }

        if instructions.isEmpty {
            messages.append("No instructions were detected.")
        }

        if ingredients.contains(where: { !$0.contains(where: \.isNumber) }) {
            messages.append("Some ingredients may be missing quantities.")
        }

        return messages
    }
}

#if os(iOS)
struct RecipeDictationView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var recognizer = RecipeDictationRecognizer()
    @State private var statusText = "Tap Start and speak your recipe title, ingredients, then instructions."

    let onComplete: (String) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(statusText)
                    .font(.footnote)
                    .foregroundStyle(AppTheme.mutedInk)

                ScrollView {
                    Text(recognizer.transcript.isEmpty ? "Your speech will appear here." : recognizer.transcript)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .foregroundStyle(AppTheme.ink)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(AppTheme.separator, lineWidth: 1)
                        )
                }

                HStack(spacing: 12) {
                    Button(recognizer.isRecording ? "Stop" : "Start") {
                        if recognizer.isRecording {
                            recognizer.stop()
                            statusText = "Recording stopped."
                        } else {
                            recognizer.start()
                            statusText = "Listening..."
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.accent)

                    Button("Clear") {
                        recognizer.transcript = ""
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }

                Text("Tip: say \"Title ... Ingredients ... Instructions ...\" so the app can split the recipe into form fields.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedInk)
            }
            .padding()
            .background(AppTheme.background)
            .navigationTitle("Dictate Recipe")
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        recognizer.stop()
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Use Text") {
                        recognizer.stop()
                        onComplete(recognizer.transcript)
                        dismiss()
                    }
                    .disabled(recognizer.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onDisappear {
                recognizer.stop()
            }
        }
    }
}

@MainActor
final class RecipeDictationRecognizer: NSObject, ObservableObject {
    @Published var transcript: String = ""
    @Published var isRecording = false

    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    func start() {
        guard !isRecording else { return }

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                guard status == .authorized else {
                    self.transcript = "Speech recognition permission is required."
                    return
                }

                AVAudioApplication.requestRecordPermission { [weak self] allowed in
                    Task { @MainActor in
                        guard let self else { return }
                        guard allowed else {
                            self.transcript = "Microphone permission is required."
                            return
                        }

                        self.beginRecording()
                    }
                }
            }
        }
    }

    func stop() {
        guard isRecording else { return }

        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        isRecording = false
    }

    private func beginRecording() {
        task?.cancel()
        task = nil

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            transcript = "Could not start audio session."
            return
        }

        request = SFSpeechAudioBufferRecognitionRequest()
        guard let request, let recognizer, recognizer.isAvailable else {
            transcript = "Speech recognition is unavailable."
            return
        }

        request.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            request.append(buffer)
        }

        audioEngine.prepare()

        do {
            try audioEngine.start()
        } catch {
            transcript = "Could not start recording."
            return
        }

        isRecording = true
        transcript = ""

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }

                if let result {
                    self.transcript = result.bestTranscription.formattedString
                }

                if error != nil || result?.isFinal == true {
                    self.stop()
                }
            }
        }
    }
}
#endif
