import AVFoundation
import Observation
import UIKit

/// The microphone, off the main thread: turning it on takes a moment and must not freeze the button.
actor Microphone {
    private var recorder = Recorder()
    private var prepared = false

    /// Sets up audio when the app opens, so a press only has to start the engine. The mic itself stays off,
    /// and mixing means opening the app doesn't stop your music.
    func prepare() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)
        prepared = true
    }

    func start() throws {
        if !prepared { try prepare() }
        // Again on every press: a phone call turns the session off.
        try AVAudioSession.sharedInstance().setActive(true)
        // A new one each time, since the old one keeps the format of a headset that may be gone.
        recorder = Recorder()
        try recorder.start()
    }

    func stop() -> (samples: [Float], rate: Double) { (recorder.stop(), recorder.sampleRate) }
    var level: Float { recorder.level }

    func rest() {
        guard !recorder.isRecording else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Microphone and model. You can talk while the model is still loading; the text waits for it.
@MainActor @Observable
final class Dictation {
    enum State { case ready, listening, transcribing }
    private(set) var state = State.ready
    private(set) var started = Date.now
    /// True once the mic is really on, a moment after the press.
    private(set) var hearing = false
    private(set) var modelReady = false
    /// Started with a tap: keeps listening until the next one.
    var handsFree = false
    private(set) var levels = [Float](repeating: 0, count: barCount)
    private(set) var copied: Note.ID?
    private(set) var loadResult = "Loading…"
    private(set) var lastResult: String?
    var problem: String?

    static let barCount = 38

    @ObservationIgnored private let store: NoteStore
    @ObservationIgnored private let microphone = Microphone()
    @ObservationIgnored private var starting: Task<Void, Error>?
    @ObservationIgnored private let transcriber = Transcriber()
    @ObservationIgnored private var model: Task<Void, Error>!
    @ObservationIgnored private var meter: Task<Void, Never>?

    init(store: NoteStore) {
        self.store = store
        store.log = { [weak self] in self?.log($0) }
        let transcriber = transcriber
        model = Task.detached(priority: .userInitiated) {
            try await transcriber.load(from: Bundle.main.resourceURL!.appending(path: "parakeet-ultra"))
        }
        Task {
            let clock = ContinuousClock.now
            do {
                try await model.value
                loadResult = seconds(since: clock)
                modelReady = true
            } catch {
                loadResult = "Failed"
                problem = "The speech model didn’t load. \(error.localizedDescription)"
            }
            log("model load: \(loadResult) \(problem ?? "")")
            await transcribeTestClip()
        }
    }

    func start() {
        guard state == .ready else { return }
        started = .now
        handsFree = false
        copied = nil
        levels = levels.map { _ in 0 }
        state = .listening
        UIApplication.shared.isIdleTimerDisabled = true
        let microphone = microphone
        let clock = ContinuousClock.now
        let starting = Task.detached(priority: .userInitiated) { try await microphone.start() }
        self.starting = starting
        meter = Task {
            do {
                try await starting.value
            } catch {
                guard !Task.isCancelled else { return }
                state = .ready
                problem = "The microphone didn’t start. \(error.localizedDescription)"
                log("mic failed: \(error)")
                return
            }
            log("mic start: \(seconds(since: clock))")
            guard !Task.isCancelled else { return }
            hearing = true
            while !Task.isCancelled {
                let level = await microphone.level
                levels.removeFirst()
                levels.append(level)
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    func cancel() {
        guard state == .listening else { return }
        state = .ready
        Task { _ = await stopRecording() }
    }

    /// Returns the new note, or nil when nothing was said.
    func finish() async -> Note? {
        guard state == .listening else { return nil }
        state = .transcribing
        defer { state = .ready }
        let (samples, rate) = await stopRecording()
        let length = Double(samples.count) / rate
        // An accidental tap isn't a dictation.
        guard length > 0.3 else {
            log(String(format: "ignored: %.2f s", length))
            return nil
        }
        do {
            try await model.value
            let clock = ContinuousClock.now
            let raw = try await transcriber.transcribe(samples: samples, sampleRate: rate)
            lastResult = String(format: "%.1f s of speech in ", length) + seconds(since: clock)
            log("dictation: \(lastResult!), \(raw.count) characters")
            let text = TextRules(removeFillers: UserDefaults.standard.bool(forKey: "removeFillers")).apply(to: raw)
            guard !text.isEmpty else {
                problem = "Nothing was heard. Check that the microphone isn’t covered."
                return nil
            }
            // Copied first, so a full disk can't lose what you said.
            let copy = UserDefaults.standard.object(forKey: "copy") as? Bool ?? true
            if copy { UIPasteboard.general.string = text }
            let note = try store.add(text)
            if copy { copied = note.id }
            return note
        } catch {
            problem = "That didn’t turn into a note. \(error.localizedDescription)"
            log("dictation failed: \(error)")
            return nil
        }
    }

    func appIsOpen(_ open: Bool) {
        let microphone = microphone
        if open {
            Task.detached { try? await microphone.prepare() }
            return
        }
        // Leaving the app ends a dictation; ask iOS for the moment it takes to write it down.
        let work = UIApplication.shared.beginBackgroundTask()
        Task {
            _ = await finish()
            await microphone.rest()
            UIApplication.shared.endBackgroundTask(work)
        }
    }

    private func stopRecording() async -> (samples: [Float], rate: Double) {
        meter?.cancel()
        hearing = false
        UIApplication.shared.isIdleTimerDisabled = false
        _ = try? await starting?.value
        return await microphone.stop()
    }

    /// `-clip name.wav` transcribes a file from Documents five times and logs it, to time a device without talking.
    private func transcribeTestClip() async {
        guard let name = UserDefaults.standard.string(forKey: "clip") else { return }
        do {
            let file = try AVAudioFile(forReading: .documentsDirectory.appending(path: name))
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
            for _ in 1...5 {
                let clock = ContinuousClock.now
                let text = try await transcriber.transcribe(samples: samples, sampleRate: file.processingFormat.sampleRate)
                log("clip \(name): \(seconds(since: clock)) \(text)")
            }
        } catch {
            log("clip failed: \(error)")
        }
        log("clip done")
    }

    private func seconds(since start: ContinuousClock.Instant) -> String {
        let time = ContinuousClock.now - start
        return String(format: "%.2f s", Double(time.components.seconds) + Double(time.components.attoseconds) / 1e18)
    }

    /// Timings and errors, never what you dictated.
    private func log(_ line: String) {
        let file = URL.documentsDirectory.appending(path: "talcual.log")
        let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (old + "\(Date.now.ISO8601Format()) \(line)\n").write(to: file, atomically: true, encoding: .utf8)
    }
}
