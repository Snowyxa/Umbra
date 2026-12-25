import AVFoundation
import Foundation
import Observation
import Speech
import UmbraKit

/// The Coach's microphone. Records everything first and turns it into text afterwards, so nothing
/// you said can be overwritten while you talk. The recording is kept until the text is there.
/// The audio stays on the phone when the iPhone can recognise your language itself.
@MainActor
@Observable
final class Dictation {
    enum State: Equatable {
        case idle
        case starting
        case recording
        case transcribing
        case failed
        case denied
        case unavailable
    }

    private(set) var state: State = .idle
    /// Recent loudness, 0...1, newest last: the moving bars.
    private(set) var levels: [Double] = []
    private(set) var seconds = 0
    /// Set once per recording, when its text is ready. Take it with `take()`.
    private(set) var heard: String?

    /// The microphone is busy or a recording still waits for its text.
    var isActive: Bool { [.starting, .recording, .transcribing, .failed].contains(state) }

    private var recorder: AVAudioRecorder?
    private var meter: Task<Void, Never>?
    private var writing: Task<Void, Never>?
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("dictation.m4a")

    func take() -> String? {
        defer { heard = nil }
        return heard
    }

    func start() async {
        guard !isActive else { return }
        state = .starting
        guard await AVAudioApplication.requestRecordPermission() else {
            state = .denied
            return
        }
        // Closed while iOS was asking.
        guard state == .starting else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default, options: .duckOthers)
            try session.setActive(true)
            let recorder = try AVAudioRecorder(url: file, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            recorder.isMeteringEnabled = true
            guard recorder.record() else {
                release()
                removeRecording()
                state = .unavailable
                return
            }
            self.recorder = recorder
            levels = []
            seconds = 0
            state = .recording
            watch()
        } catch {
            release()
            removeRecording()
            state = .unavailable
        }
    }

    /// Done talking: turn the recording into text.
    func finish() {
        guard state == .recording else { return }
        release()
        transcribe()
    }

    func retry() {
        guard state == .failed else { return }
        transcribe()
    }

    /// Throw the recording away.
    func cancel() {
        // Closing the chat without having talked: the sound of other apps is left alone.
        if state != .idle { release() }
        writing?.cancel()
        writing = nil
        removeRecording()
        state = .idle
    }

    private func removeRecording() { try? FileManager.default.removeItem(at: file) }

    private func watch() {
        meter = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self, let recorder = self.recorder else { return }
                // A phone call or leaving the app stops the recorder: keep what was said.
                guard recorder.isRecording else {
                    self.finish()
                    return
                }
                recorder.updateMeters()
                let loudness = max(0, 1 + Double(recorder.averagePower(forChannel: 0)) / 50)
                self.levels = Array((self.levels + [loudness]).suffix(32))
                self.seconds = Int(recorder.currentTime)
            }
        }
    }

    private func release() {
        meter?.cancel()
        meter = nil
        recorder?.stop()
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func transcribe() {
        state = .transcribing
        writing = Task {
            let text = try? await Self.text(of: file)
            // Cancelled in the meantime. Maybe a next recording is already being written out.
            guard !Task.isCancelled, state == .transcribing else { return }
            guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
                state = .failed
                return
            }
            removeRecording()
            heard = text
            state = .idle
        }
    }

    private nonisolated static func text(of url: URL) async throws -> String {
        // iOS 26's long-form recogniser, the good one.
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let text = try? await longForm(url), !text.isEmpty {
            return text
        }
        #endif
        try Task.checkCancellation()
        return try await classic(url)
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private nonisolated static func longForm(_ url: URL) async throws -> String {
        guard SpeechTranscriber.isAvailable else { throw Failure.unsupported }
        var supported = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
        if supported == nil {
            supported = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
        }
        guard let locale = supported else { throw Failure.unsupported }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [],
                                            reportingOptions: [], attributeOptions: [])
        // The first time, iOS downloads the language.
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await download.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        async let all = transcriber.results.reduce(AttributedString()) { $0 + $1.text }
        if let last = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: url)) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return String(try await all.characters)
    }
    #endif

    /// Before iOS 26, or for a language the new recogniser doesn't know.
    private nonisolated static func classic(_ url: URL) async throws -> String {
        let allowed = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        let local = SFSpeechRecognizer(locale: .current)
        guard allowed,
              let recognizer = local?.isAvailable == true ? local : SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable else { throw Failure.unsupported }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }

        return try await withCheckedThrowingContinuation { continuation in
            var pieces = TranscriptPieces()
            var done = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !done else { return }
                if let result {
                    pieces.hear(result.bestTranscription.formattedString,
                                complete: result.isFinal || result.speechRecognitionMetadata != nil)
                }
                guard error != nil || result?.isFinal == true else { return }
                done = true
                if let error, pieces.text.isEmpty {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: pieces.text)
                }
            }
        }
    }

    private enum Failure: Error { case unsupported }
}
