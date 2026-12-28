import Foundation

/// 앱 안에서 Claude Code를 실행한다. 파일 읽기·검색·수정만 할 수 있고 명령 실행 도구는 주지 않는다.
/// 모든 상태는 메인 스레드에서만 바꾼다.
final class CodeRunner: ObservableObject {
    static let shared = CodeRunner()

    struct Line: Identifiable {
        enum Kind { case user, text, tool, error }
        let id = UUID()
        let kind: Kind
        let text: String
    }

    @Published private(set) var log: [Line] = []
    @Published private(set) var running = false
    private(set) var lastRequest: String?
    var onFinish: ((String) -> Void)?

    private var process: Process?
    private var sessionID: String?
    private var sessionFolder: String?
    private var stopped = false

    var hasSession: Bool { sessionID != nil }

    /// 작업 범위가 너무 넓은 폴더면 이유를 돌려준다.
    static func problem(with folder: String) -> String? {
        let path = URL(fileURLWithPath: folder).resolvingSymlinksInPath().path
        let home = NSHomeDirectory()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return "작업 폴더를 찾을 수 없어요. 다시 골라 주세요."
        }
        let tooBroad = ["", "/Desktop", "/Documents", "/Downloads", "/Library"].map { home + $0 }
        if tooBroad.contains(path) || path == "/" || home.hasPrefix(path + "/") {
            return "이 폴더는 범위가 너무 넓어요. 코드 탭에서 프로젝트 폴더를 골라 주세요."
        }
        return nil
    }

    /// 시작하지 못하면 이유를 돌려준다.
    @discardableResult
    func run(_ prompt: String, folder: String) -> String? {
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if prompt.isEmpty { return "맡길 일을 알려 주세요." }
        if running { return "지금 다른 코딩 작업을 하고 있어요. 끝나거나 멈춘 뒤에 다시 말해 주세요." }
        if let problem = Self.problem(with: folder) { return problem }
        guard let claude = Brain.claudePath else { return "Claude Code를 찾지 못했어요." }
        if folder != sessionFolder { reset() }

        var arguments = ["-p", "--output-format", "stream-json", "--verbose",
                         "--tools", "Read,Glob,Grep,Edit,Write", "--permission-mode", "acceptEdits",
                         "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands",
                         "--append-system-prompt", """
                         한국어로 짧게 답한다. 명령은 실행할 수 없으니 설치, 빌드, 테스트가 필요하면 사용자가 직접 할 명령을 알려 준다. \
                         작업 폴더에 CLAUDE.md가 있으면 먼저 읽고 따른다. 마지막에는 바꾼 파일을 알려 준다.
                         """]
        if let sessionID { arguments += ["--resume", sessionID] }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: claude)
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: folder)
        process.environment = Brain.environment
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            input.fileHandleForWriting.write(Data(prompt.utf8))
            try input.fileHandleForWriting.close()
        } catch {
            return "Claude Code를 실행하지 못했어요: \(error.localizedDescription)"
        }

        self.process = process
        sessionFolder = folder
        lastRequest = prompt
        stopped = false
        running = true
        log.append(Line(kind: .user, text: prompt))

        DispatchQueue.global(qos: .userInitiated).async {
            var buffer = Data()
            var finished = false
            while true {
                let chunk = output.fileHandleForReading.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)
                while let newline = buffer.firstIndex(of: 0x0A) {
                    let line = Data(buffer[buffer.startIndex..<newline])
                    buffer.removeSubrange(buffer.startIndex...newline)
                    guard let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
                    if event["type"] as? String == "result" { finished = true }
                    DispatchQueue.main.async { self.handle(event, folder: folder) }
                }
            }
            process.waitUntilExit()
            DispatchQueue.main.async { self.end(finished: finished) }
        }
        return nil
    }

    private func handle(_ event: [String: Any], folder: String) {
        if let id = event["session_id"] as? String, !stopped { sessionID = id }
        switch event["type"] as? String {
        case "assistant":
            let content = (event["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            for block in content {
                if let text = block["text"] as? String, !text.isEmpty {
                    log.append(Line(kind: .text, text: text))
                } else if block["type"] as? String == "tool_use", let name = block["name"] as? String {
                    let input = block["input"] as? [String: Any]
                    var target = input?["file_path"] as? String ?? input?["pattern"] as? String ?? ""
                    if target.hasPrefix(folder + "/") { target.removeFirst(folder.count + 1) }
                    let verb = ["Read": "읽기", "Edit": "수정", "Write": "작성", "Glob": "찾기", "Grep": "검색"][name] ?? name
                    log.append(Line(kind: .tool, text: "\(verb)  \(target)"))
                }
            }
        case "result":
            if event["is_error"] as? Bool == true {
                log.append(Line(kind: .error, text: event["result"] as? String ?? "작업을 마치지 못했어요."))
                onFinish?("코딩 작업을 마치지 못했어요. 코드 탭을 확인해 주세요.")
            } else {
                let denied = (event["permission_denials"] as? [Any])?.count ?? 0
                if denied > 0 { log.append(Line(kind: .error, text: "허용 범위를 벗어난 시도 \(denied)건은 막았어요.")) }
                onFinish?("코딩 작업이 끝났어요. 코드 탭에서 확인해 주세요.")
            }
        default: break
        }
    }

    private func end(finished: Bool) {
        running = false
        process = nil
        if stopped {
            log.append(Line(kind: .error, text: "멈췄어요. 그때까지 수정한 파일은 그대로 남아 있어요."))
        } else if !finished {
            log.append(Line(kind: .error, text: "Claude Code가 중간에 끝났어요. 인터넷과 로그인을 확인해 주세요."))
            sessionID = nil
            onFinish?("코딩 작업이 중간에 끊겼어요.")
        }
    }

    func stop() {
        guard running else { return }
        stopped = true
        process?.terminate()
    }

    func reset() {
        guard !running else { return }
        sessionID = nil
        lastRequest = nil
        log = []
    }
}
