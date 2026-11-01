import Foundation
import FoundationModels
import ImageIO
import Vision

/// Turns a screenshot into a short, searchable name. Everything runs on this Mac:
/// Vision reads the text, Apple's on-device model looks at the image itself.
enum Namer {
    static let instructions = """
    You name screenshots so their owner can find them later by searching.
    Output 3 to 6 lowercase words separated by spaces. No punctuation, no file extension, nothing else.
    Start with the app or website if one is recognizable (youtube, slack, excel, chrome, fireblocks, github, terminal).
    Then the most specific subject: a title, person or company name, ticker, error message, or amount.
    If it is a photo or a video frame, describe who or what is in it instead of reading stray text.
    Never use the words screenshot, image, picture, screen, window, interface, page, showing, displaying.
    """

    static var modelAvailable: Bool { SystemLanguageModel.default.isAvailable }

    /// Returns raw words for a name, or nil when there is nothing to go on.
    static func suggest(for url: URL, appHint: String?) async -> String? {
        let text = recognizedText(url)
        if modelAvailable {
            let session = LanguageModelSession(instructions: instructions)
            var context = "Text visible in it, largest first:\n\(text.prefix(1500))"
            if let appHint { context += "\n\n\(appHint) was the frontmost app when it was taken." }
            do {
                let reply = try await session.respond {
                    "Name this screenshot."
                    Attachment(imageURL: url)
                    context
                }
                let words = reply.content
                let count = slug(words).split(separator: "-").count
                if count >= 2 { return words }
                if count == 1 { return [words, fallback(text: text, appHint: appHint)].compactMap { $0 }.joined(separator: " ") }
            } catch {
                NSLog("Screenshot Renamer: model failed for \(url.lastPathComponent): \(error)")
            }
        }
        return fallback(text: text, appHint: appHint)
    }

    /// Text-only name: the app, then the first substantial line of the largest text.
    static func fallback(text: String, appHint: String?) -> String? {
        let line = text.split(separator: "\n").first { line in
            line.split(separator: " ").filter { $0.count > 2 && $0.contains(where: \.isLetter) }.count >= 2
        }
        let parts = [appHint, line.map { String($0) }].compactMap { $0 }
        let joined = parts.joined(separator: " ")
        return slug(joined).isEmpty ? nil : joined
    }

    /// Recognized text, largest type first (titles and headings carry the meaning).
    static func recognizedText(_ url: URL) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do { try VNImageRequestHandler(url: url).perform([request]) } catch { return "" }
        return (request.results ?? [])
            .sorted { $0.boundingBox.height > $1.boundingBox.height }
            .prefix(60)
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }

    /// Loads the OCR model once so the first real screenshot isn't slow.
    static func prewarm() {
        let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        guard let image = ctx.makeImage() else { return }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try? VNImageRequestHandler(cgImage: image).perform([request])
        if modelAvailable { LanguageModelSession(instructions: instructions).prewarm() }
    }

    static let bannedWords: Set<String> = [
        "screenshot", "screen", "shot", "image", "picture", "window", "interface", "page",
        "showing", "displaying", "png", "jpg", "jpeg", "a", "an", "the", "of", "with",
    ]

    /// "Slack — Gas refill FAILED on Base!" -> "slack-gas-refill-failed-on-base"
    static func slug(_ raw: String, maxWords: Int = 7, maxLength: Int = 60) -> String {
        let firstLine = raw.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let folded = firstLine.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: .init(identifier: "en_US"))
            .lowercased()
        let cleaned = String(folded.unicodeScalars.map { ("a"..."z").contains($0) || ("0"..."9").contains($0) ? Character($0) : " " })
        var words: [String] = []
        for word in cleaned.split(separator: " ").map(String.init) where !bannedWords.contains(word) {
            if words.last == word { continue }
            if words.count == maxWords { break }
            if (words + [word]).joined(separator: "-").count > maxLength { break }
            words.append(word)
        }
        return words.joined(separator: "-")
    }
}
