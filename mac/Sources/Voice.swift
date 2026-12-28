import AVFoundation
import Speech

/// 음성 입력(말 → 글)과 음성 답변(글 → 말). 모든 상태는 메인 스레드에서만 바꾼다.
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Voice()

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let engine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var silence: Timer?
    private var heard = ""
    private var session = 0
    private var onFinish: ((String) -> Void)?
    var onSpeechEnd: (() -> Void)?

    private(set) var listening = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: 듣기

    func start(partial: @escaping (String) -> Void,
               finish: @escaping (String) -> Void,
               failure: @escaping (String) -> Void) {
        synthesizer.stopSpeaking(at: .immediate)
        SFSpeechRecognizer.requestAuthorization { status in
            AVCaptureDevice.requestAccess(for: .audio) { micAllowed in
                DispatchQueue.main.async {
                    guard status == .authorized, micAllowed else {
                        failure("시스템 설정 → 개인정보 보호 및 보안에서 마이크와 음성 인식을 허용해 주세요.")
                        return
                    }
                    self.begin(partial: partial, finish: finish, failure: failure)
                }
            }
        }
    }

    private func begin(partial: @escaping (String) -> Void,
                       finish: @escaping (String) -> Void,
                       failure: @escaping (String) -> Void) {
        guard !listening else { return }
        guard let recognizer, recognizer.isAvailable else { failure("지금은 한국어 음성 인식을 쓸 수 없어요."); return }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }

        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { failure("사용할 수 있는 마이크가 없어요."); return }
        node.removeTap(onBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        engine.prepare()
        do { try engine.start() } catch { failure("마이크를 시작하지 못했어요."); return }

        self.request = request
        heard = ""
        listening = true
        onFinish = finish
        session += 1
        let current = session

        task = recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            DispatchQueue.main.async {
                guard current == self.session, self.listening else { return }
                if let text, !text.isEmpty {
                    self.heard = text
                    partial(text)
                    self.waitForSilence(1.6)
                }
                if isFinal || error != nil { self.stop() }
            }
        }
        waitForSilence(7)
    }

    private func waitForSilence(_ seconds: TimeInterval) {
        silence?.invalidate()
        silence = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in self?.stop() }
    }

    /// 듣기를 끝내고 지금까지 들은 말을 넘긴다.
    func stop() {
        guard listening else { return }
        listening = false
        silence?.invalidate()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        let done = onFinish
        onFinish = nil
        done?(heard)
    }

    // MARK: 말하기

    func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        synthesizer.speak(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onSpeechEnd?() }
    }
}
