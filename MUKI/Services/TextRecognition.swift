import CoreGraphics
import Foundation
import Vision

/// Texterkennung auf dem iPhone (Vision) – z. B. für die Nährwerttabelle auf einer Packung.
enum TextRecognition {
    /// Erkannter Text, zeilenweise von oben nach unten. Werte, die auf gleicher Höhe stehen
    /// (Bezeichnung links, Zahl rechts), werden zu einer Zeile zusammengefügt.
    static func lines(in image: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = [Locale.Language(identifier: "de-DE"), Locale.Language(identifier: "en-US")]
        let observations = try await request.perform(on: image)

        struct Fragment { let text: String; let midY: Double; let minX: Double; let height: Double }
        let fragments = observations.compactMap { observation -> Fragment? in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox.cgRect
            return Fragment(text: text, midY: Double(box.midY), minX: Double(box.minX), height: Double(box.height))
        }
        // Vision misst y von unten → absteigend sortieren = von oben nach unten.
        let sorted = fragments.sorted { $0.midY > $1.midY }
        var rows: [[Fragment]] = []
        for fragment in sorted {
            if let last = rows.last?.first, abs(last.midY - fragment.midY) < max(last.height, fragment.height) * 0.5 {
                rows[rows.count - 1].append(fragment)
            } else {
                rows.append([fragment])
            }
        }
        return rows
            .map { $0.sorted { $0.minX < $1.minX }.map(\.text).joined(separator: " ") }
            .joined(separator: "\n")
    }
}
