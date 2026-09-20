import Foundation
import Speech
import AVFoundation
import Observation
import os

/// "Talk to Pip": on-device speech → text → catalog search. Nothing is sent anywhere.
@Observable
final class VoiceSearch {
    enum State: Equatable { case idle, requesting, listening, denied, unavailable, error(String) }

    var state: State = .idle {
        didSet { Self.log.info("voice state → \(String(describing: self.state), privacy: .public)") }
    }
    var transcript: String = ""
    private static let log = Logger(subsystem: "com.blakeyoung.pillbuddy", category: "voice")

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var silenceTimer: Timer?

    var isListening: Bool { state == .listening }

    func toggle() {
        isListening ? stop() : start()
    }

    func start() {
        guard let recognizer, recognizer.isAvailable else { state = .unavailable; return }
        state = .requesting
        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            DispatchQueue.main.async {
                guard let self else { return }
                guard auth == .authorized else { self.state = .denied; return }
                AVAudioApplication.requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard granted else { self.state = .denied; return }
                        self.beginListening()
                    }
                }
            }
        }
    }

    private func beginListening() {
        transcript = ""
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            if #available(iOS 13, *) { req.requiresOnDeviceRecognition = recognizer?.supportsOnDeviceRecognition ?? false }
            request = req

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in req.append(buffer) }
            audioEngine.prepare()
            try audioEngine.start()
            state = .listening

            task = recognizer?.recognitionTask(with: req) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                        self.restartSilenceTimer()
                        if result.isFinal { self.stop() }
                    }
                    if let error, self.state == .listening {
                        Self.log.notice("recognition error: \(error.localizedDescription, privacy: .public)")
                        self.state = .error("Couldn't hear you. Try again, or type it.")
                        self.stop()
                    }
                }
            }
            restartSilenceTimer()
        } catch {
            Self.log.error("audio start failed: \(error.localizedDescription, privacy: .public)")
            state = .error("Couldn't start the microphone. Try again, or type it.")
            stop()
        }
    }

    /// Stop on our own after 1.6s of no new words, so the user never has to tap twice.
    private func restartSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: false) { [weak self] _ in
            self?.stop()
        }
    }

    func stop() {
        silenceTimer?.invalidate()
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if case .error = state {} else if state != .denied && state != .unavailable { state = .idle }
    }
}
