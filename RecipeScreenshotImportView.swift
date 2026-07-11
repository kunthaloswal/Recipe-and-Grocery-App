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
    @State private var errorMessage: String?

#if os(iOS)
    @State private var selectedItems: [PhotosPickerItem] = []
#endif

    let onComplete: ([String]) -> Void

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
                    Button("Use Text") {
                        let cleaned = recognizedBlocks
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        onComplete(cleaned)
                        dismiss()
                    }
                    .disabled(recognizedBlocks.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                }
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
            set: { recognizedBlocks[index] = $0 }
        )
    }

#if os(iOS)
    private func recognizeText(from items: [PhotosPickerItem]) {
        guard !items.isEmpty else {
            recognizedBlocks = []
            errorMessage = nil
            return
        }

        isProcessing = true
        errorMessage = nil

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
