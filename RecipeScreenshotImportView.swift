import SwiftUI
#if os(iOS)
import PhotosUI
import UIKit
import Vision
#endif

struct RecipeScreenshotImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var recognizedBlocks: [String] = []
    @State private var isProcessing = false
    @State private var isPreparingWithAI = false
    @State private var errorMessage: String?
    @State private var preparedDraft: RecipeImportDraft?
    @State private var showImportStatusAlert = false

#if os(iOS)
    @State private var selectedItems: [PhotosPickerItem] = []
#endif

    let onComplete: (RecipeImportDraft) -> Void

    var body: some View {
        NavigationStack {
            Form {
#if os(iOS)
                Section("Screenshots") {
                    PhotosPicker(
                        selection: $selectedItems,
                        maxSelectionCount: 10,
                        matching: .images
                    ) {
                        ImportScreenshotRow()
                    }

                    if isProcessing {
                        ProgressView("Reading screenshots...")
                            .tint(AppTheme.accent)
                    } else if isPreparingWithAI {
                        ProgressView("Checking with Apple Intelligence...")
                            .tint(AppTheme.accent)
                    }
                }
#else
                Section("Screenshots") {
                    Text("Screenshot import is available on iPhone and iPad.")
                        .foregroundStyle(AppTheme.mutedInk)
                }
#endif

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }

                if let preparedDraft {
                    Section {
                        LLMStatusBanner(status: preparedDraft.importStatus)
                    }
                }

                if !recognizedBlocks.isEmpty {
                    Section("Recognized Text") {
                        ForEach(recognizedBlocks.indices, id: \.self) { index in
                            TextEditor(text: binding(for: index))
                                .frame(minHeight: 130)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle("Import Screenshots")
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(preparedDraft == nil ? "Run AI" : "Review Draft") {
                        if let preparedDraft {
                            onComplete(preparedDraft)
                            dismiss()
                        } else {
                            prepareRecognizedTextForReview()
                        }
                    }
                    .disabled(
                        isProcessing
                        || isPreparingWithAI
                        || recognizedBlocks.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    )
                }
            }
            .alert(preparedDraft?.importStatus.title ?? "Screenshot Import", isPresented: $showImportStatusAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(preparedDraft?.importStatus.message ?? "")
            }
#if os(iOS)
            .onChange(of: selectedItems) { _, newItems in
                recognizeText(from: newItems)
            }
#endif
        }
    }

    private func binding(for index: Int) -> Binding<String> {
        Binding(
            get: { recognizedBlocks[index] },
            set: {
                recognizedBlocks[index] = $0
                preparedDraft = nil
            }
        )
    }

    private func prepareRecognizedTextForReview() {
        let cleaned = recognizedBlocks
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !cleaned.isEmpty else { return }

        isPreparingWithAI = true
        errorMessage = nil

        Task {
            let draft = await makeDraft(from: cleaned.joined(separator: "\n"))

            await MainActor.run {
                preparedDraft = draft
                isPreparingWithAI = false
                showImportStatusAlert = true
            }
        }
    }

    private func makeDraft(from text: String) async -> RecipeImportDraft {
        let cleanedText = RecipeImportTextCleaner.cleanedOCRText(text)

        do {
            let parsedRecipe = try await RecipeAppleLLMParser.parse(cleanedText)
            return RecipeImportDraft(
                source: "Screenshots",
                importStatus: .appleIntelligenceUsed,
                title: parsedRecipe.title ?? "",
                ingredients: parsedRecipe.ingredients,
                instructions: parsedRecipe.instructions,
                originalText: text
            )
        } catch {
            let message = appleIntelligenceFailureMessage(for: error)
            let fallbackRecipe = RecipeTextParser.parse(cleanedText)

            return RecipeImportDraft(
                source: "Screenshots",
                importStatus: .appleIntelligenceNotUsed(reason: message),
                title: fallbackRecipe.title ?? "",
                ingredients: fallbackRecipe.ingredients,
                instructions: fallbackRecipe.instructions,
                originalText: text
            )
        }
    }

    private func appleIntelligenceFailureMessage(for error: Error) -> String {
        let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        return "\(reason) The LLM did not run."
    }

#if os(iOS)
    private func recognizeText(from items: [PhotosPickerItem]) {
        guard !items.isEmpty else {
            recognizedBlocks = []
            errorMessage = nil
            preparedDraft = nil
            return
        }

        isProcessing = true
        isPreparingWithAI = false
        errorMessage = nil
        preparedDraft = nil

        Task {
            var blocks: [String] = []

            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data),
                      let cgImage = image.cgImage else {
                    continue
                }

                let text = await recognizeText(in: cgImage)
                if !text.isEmpty {
                    blocks.append(text)
                }
            }

            await MainActor.run {
                recognizedBlocks = blocks
                errorMessage = blocks.isEmpty ? "No readable recipe text was found in the selected screenshots." : nil
                isProcessing = false
            }

            if !blocks.isEmpty {
                await MainActor.run {
                    isPreparingWithAI = true
                }

                let draft = await makeDraft(from: blocks.joined(separator: "\n"))

                await MainActor.run {
                    preparedDraft = draft
                    isPreparingWithAI = false
                    showImportStatusAlert = true
                }
            }
        }
    }

    private func recognizeText(in image: CGImage) async -> String {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let lines = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: image)
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: "")
            }
        }
    }
#endif
}

private struct LLMStatusBanner: View {
    let status: RecipeImportStatus

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: status.systemImage)
                .font(.title3.weight(.bold))
                .foregroundStyle(status.tint)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(status.title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(AppTheme.ink)

                Text(status.message)
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct ImportScreenshotRow: View {
    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.accentSoft)
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text("Select Recipe Screenshots")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)

                Text("Pick up to 10 images for long recipes.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedInk)
            }
        }
        .padding(.vertical, 6)
    }
}
