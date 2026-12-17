import AppKit
import CoreGraphics
import OSLog
import Vision

final class TextOCRService {
    private let logger = Logger(subsystem: "dev.litty.app", category: "ocr")

    func extractText(from image: CGImage) async -> String {
        await Task.detached(priority: .userInitiated) { () -> String in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true

            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform([request])
            } catch {
                return ""
            }

            let observations = request.results ?? []
            return observations
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }.value
    }

    @discardableResult
    func recognizeAndCopy(image: CGImage, on screen: NSScreen?) async -> String? {
        let extracted = await extractText(from: image)

        if extracted.isEmpty {
            logger.info("OCR found no text in selection")
            LittyFloatingToast.shared.show(
                message: "No text found",
                symbolName: "text.viewfinder",
                accent: .caution,
                on: screen
            )
            return nil
        }

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(extracted, forType: .string)

        let lines = extracted.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let firstLine = (lines.first ?? extracted)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let preview = firstLine.count > 28 ? String(firstLine.prefix(27)) + "…" : firstLine
        let summary = lines.count > 1
            ? "Copied \"\(preview)\" (+\(lines.count - 1)L)"
            : "Copied \"\(preview)\""

        logger.info("OCR copied \(extracted.count) chars (\(lines.count) lines)")
        LittyFloatingToast.shared.show(
            message: summary,
            symbolName: "checkmark.circle.fill",
            accent: .nominal,
            on: screen,
            duration: 2.0
        )
        return extracted
    }

    func dismissToast() {
        LittyFloatingToast.shared.dismiss()
    }
}
