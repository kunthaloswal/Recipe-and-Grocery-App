import SwiftUI
#if os(iOS)
import Speech
import AVFoundation
#endif

private struct RecipeImportDraft: Identifiable {
    let id = UUID()
    let source: String
    var title: String
    var ingredients: [String]
    var instructions: [String]
    var originalText: String
}

struct AddRecipeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var recipeStore: RecipeStore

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
            Form {
                Section {
                    HStack(spacing: 10) {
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
                    .buttonStyle(.plain)

                    if isPreparingImport {
                        ProgressView("Apple Intelligence is cleaning the recipe...")
                            .font(.caption)
                            .tint(AppTheme.accent)
                    } else if let importMessage {
                        Text(importMessage)
                            .font(.caption)
                            .foregroundStyle(AppTheme.mutedInk)
                    }
                }

                Section("Recipe") {
                    TextField("Title", text: $title)
                }

                Section("Ingredients") {
                    TextEditor(text: $ingredientsText)
                        .frame(minHeight: 160)
                }

                Section("Instructions") {
                    TextEditor(text: $instructionsText)
                        .frame(minHeight: 180)
                }

                Section("Tags") {
                    TextField("Comma-separated tags", text: $tagsText)
                    Text("Tags are editable and help the weekly planner avoid showing duplicate-tag recipes.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle(existingRecipe == nil ? "Add Recipe" : "Edit Recipe")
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
                RecipeScreenshotImportView { importedBlocks in
                    prepareImportedBlocksForReview(importedBlocks)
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

    private func prepareImportedBlocksForReview(_ blocks: [String]) {
        guard !blocks.isEmpty else { return }
        prepareTextForReview(blocks.joined(separator: "\n"), source: "Screenshots")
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
                    isPreparingImport = false
                    importMessage = message
                    importAlertMessage = message
                }
            }
        }
    }

    private func appleIntelligenceFailureMessage(for error: Error) -> String {
        let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        return "\(reason) The LLM did not run, so the recipe was not auto-filled."
    }

    private func showImportReview(afterDismissalWith draft: RecipeImportDraft) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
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
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(AppTheme.softFill.opacity(0.72), in: Capsule())
    }
}

private struct RecipeImportReviewView: View {
    @Environment(\.dismiss) private var dismiss

    let source: String
    let originalText: String
    let onUseDraft: (RecipeImportDraft) -> Void

    @State private var title: String
    @State private var ingredientsText: String
    @State private var instructionsText: String

    init(draft: RecipeImportDraft, onUseDraft: @escaping (RecipeImportDraft) -> Void) {
        self.source = draft.source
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
                        Image(systemName: "sparkles")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(AppTheme.produce)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("LLM Used")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(AppTheme.ink)

                            Text("Apple Intelligence cleaned this recipe. Review it before filling the form.")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.mutedInk)
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 2)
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
