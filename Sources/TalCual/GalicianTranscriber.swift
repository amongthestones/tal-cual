import FluidAudio
import Foundation
import WhisperKit

/// Galician: Proxecto Nós's Whisper large-v3 turbo, fine-tuned on Galician and
/// converted for the Neural Engine. Loaded from disk with downloading turned
/// off, tokenizer included, so it never reaches the network either.
actor GalicianTranscriber {
    private var kit: WhisperKit?
    private let converter = AudioConverter()

    func load(from directory: URL) async throws {
        kit = try await WhisperKit(WhisperKitConfig(
            modelFolder: directory.path,
            tokenizerFolder: directory,
            verbose: false,
            logLevel: .error,
            load: true,
            download: false))
        _ = try? await transcribe(samples: [Float](repeating: 0, count: 16_000), sampleRate: 16_000)
    }

    func unload() {
        kit = nil
    }

    func transcribe(samples: [Float], sampleRate: Double) async throws -> String {
        guard let kit else { return "" }
        let audio = sampleRate == 16_000 ? samples : try converter.resample(samples, from: sampleRate)
        var options = DecodingOptions(language: "gl", detectLanguage: false, skipSpecialTokens: true, withoutTimestamps: true)
        // Whisper drops a passage it's unsure of, which in dictation means
        // pasting nothing. Keep only the check that stops repetition loops.
        options.logProbThreshold = nil
        options.firstTokenLogProbThreshold = nil
        options.noSpeechThreshold = nil
        return try await kit.transcribe(audioArray: audio, decodeOptions: options)
            .map(\.text).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
