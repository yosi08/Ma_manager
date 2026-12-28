import AVFoundation
import Speech

/// 음성 입력(말 → 글)과 음성 답변(글 → 말). 모든 상태는 메인 스레드에서만 바꾼다.
final class Voice: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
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
    private var player: AVAudioPlayer?
    private var speech = 0  // 늦게 도착한 음성은 버리기 위한 번호

    private(set) var listening = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: 듣기

    func start(partial: @escaping (String) -> Void,
               finish: @escaping (String) -> Void,
               failure: @escaping (String) -> Void) {
        stopSpeaking()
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

    /// 마이크로소프트 뉴럴 음성은 따로 설치한 edge-tts 프로그램으로 만든다.
    static var edgeTTS: String? {
        let home = NSHomeDirectory()
        return ["\(home)/Library/Application Support/MaManager/tts-venv/bin/edge-tts", "\(home)/.local/bin/edge-tts",
                "/opt/homebrew/bin/edge-tts", "/usr/local/bin/edge-tts",
                "/Library/Frameworks/Python.framework/Versions/Current/bin/edge-tts"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func stopSpeaking() {
        speech += 1
        synthesizer.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
    }

    func speak(_ text: String, voice: String) {
        stopSpeaking()
        guard voice != "system", let tool = Self.edgeTTS else { return speakWithSystem(text) }
        let current = speech
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("mamanager-\(UUID().uuidString).mp3")
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = ["--voice", voice, "--text=\(text)", "--write-media", file.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            var made = false
            if (try? process.run()) != nil {
                let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: timeout)
                process.waitUntilExit()
                timeout.cancel()
                made = process.terminationStatus == 0
            }
            let data = made ? try? Data(contentsOf: file) : nil
            try? FileManager.default.removeItem(at: file)
            DispatchQueue.main.async {
                guard current == self.speech else { return }
                // 인터넷이 없거나 서비스가 막혔으면 시스템 음성으로 말한다
                guard let data, let player = try? AVAudioPlayer(data: data) else { return self.speakWithSystem(text) }
                self.player = player
                player.delegate = self
                player.play()
            }
        }
    }

    private func speakWithSystem(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        synthesizer.speak(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onSpeechEnd?() }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { self.onSpeechEnd?() }
    }
}
