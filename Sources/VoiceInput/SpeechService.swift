import AVFoundation
import Speech

final class SpeechService {
    var onPartialText: ((String) -> Void)?
    var onFinalText: ((String) -> Void)?
    var onAudioLevel: ((Float) -> Void)?
    var onError: ((Error) -> Void)?

    private let audioEngine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private(set) var isRunning = false
    private var lastTranscript: String = ""

    func requestAuthorization(_ completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                completion(status == .authorized)
            }
        }
    }

    func start(localeIdentifier: String) {
        stop()

        let locale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            onError?(NSError(domain: "VoiceInput", code: -1,
                             userInfo: [NSLocalizedDescriptionKey: "Speech recognizer unavailable for \(localeIdentifier)"]))
            return
        }
        self.recognizer = recognizer

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = false
        if #available(macOS 13, *) {
            req.addsPunctuation = true
        }
        self.request = req

        let input = audioEngine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.request?.append(buffer)
            let level = Self.computeRMS(buffer: buffer)
            DispatchQueue.main.async {
                self.onAudioLevel?(level)
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            onError?(error)
            return
        }

        isRunning = true
        lastTranscript = ""

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let text = result.bestTranscription.formattedString
                self.lastTranscript = text
                DispatchQueue.main.async {
                    self.onPartialText?(text)
                }
                if result.isFinal {
                    DispatchQueue.main.async {
                        self.onFinalText?(text)
                    }
                }
            }
            if let error {
                let nsError = error as NSError
                // 203 = no speech detected; ignore
                if nsError.code != 203 {
                    DispatchQueue.main.async {
                        self.onError?(error)
                    }
                }
            }
        }
    }

    /// Stop capturing audio but keep recognition task alive briefly to flush
    /// the final transcript. Returns the latest known transcript synchronously.
    @discardableResult
    func finish() -> String {
        guard isRunning else { return lastTranscript }
        isRunning = false
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        request?.endAudio()
        // Let the recognition task finalize asynchronously; final callback fires onFinalText.
        return lastTranscript
    }

    func stop() {
        if audioEngine.isRunning {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        isRunning = false
    }

    private static func computeRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameCount = Int(buffer.frameLength)
        if frameCount == 0 { return 0 }
        var sum: Float = 0
        for i in 0..<frameCount {
            let v = channelData[i]
            sum += v * v
        }
        let mean = sum / Float(frameCount)
        let rms = sqrt(mean)
        // Map to a 0..1 envelope with a soft curve.
        let normalized = min(1.0, max(0.0, rms * 6.0))
        return normalized
    }
}
