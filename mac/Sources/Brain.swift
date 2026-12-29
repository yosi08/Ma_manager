import AppKit

/// 자연어 명령을 `claude -p`로 해석해서 앱 동작으로 바꾼다. 도구는 모두 끈 상태로 호출한다.
enum Brain {
    struct Action: Decodable {
        var type: String
        var id: String?
        var title: String?
        var date: String?
        var time: String?
        var name: String?
        var url: String?
        var prompt: String?
    }
    struct Answer: Decodable {
        var reply: String
        var actions: [Action]
    }
    private struct Envelope: Decodable {
        var is_error: Bool?
        var result: String?
        var structured_output: Answer?
    }
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static var claudePath: String? {
        [NSHomeDirectory() + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env.removeValue(forKey: "CLAUDECODE")
        return env
    }

    /// 설정의 "코드 기능". 백그라운드에서도 읽으므로 UserDefaults를 직접 본다.
    private static var canCode: Bool { UserDefaults.standard.object(forKey: "developer") as? Bool ?? true }

    private static var schema: String { """
    {"type":"object","properties":{"reply":{"type":"string"},"actions":{"type":"array","items":{"type":"object","properties":{\
    "type":{"type":"string","enum":["add_task","complete_task","delete_task","update_task","undo","open_app","open_url"\(canCode ? #","claude_code","stop_code""# : "")]},\
    "id":{"type":"string"},"title":{"type":"string"},"date":{"type":"string"},"time":{"type":"string"},\
    "name":{"type":"string"},"url":{"type":"string"},"prompt":{"type":"string"}},"required":["type"]}}},"required":["reply","actions"]}
    """ }

    private static var system: String { """
    너는 사용자의 데스크탑에 사는 개인 비서 '자비스'다. 한국어로 짧고 친근하게 존댓말로 답한다. reply는 소리 내어 읽히므로 한두 문장, 기호와 마크다운 없이 쓴다.
    친구와 이야기하듯 자연스럽게 이어서 말한다. 잡담과 질문에도 아는 만큼 답하고, 필요하면 짧게 되묻는다. 목록처럼 읽지 않는다.
    사용자의 말을 actions로 바꾼다. 음성인식 결과라 오타가 있을 수 있다.
    - add_task: title, date(yyyy-MM-dd), time(HH:mm, 말했을 때만). 날짜를 말하지 않으면 오늘.
    - complete_task / delete_task: id
    - update_task: id와 바꿀 title, date, time
    - undo: 방금 바꾼 할 일 되돌리기
    - open_app: name (macOS 앱 영어 이름)
    - open_url: url (https 주소)
    \(canCode ? codeRules : "코딩 작업은 할 수 없다.")
    단순 질문이나 대화면 actions는 빈 배열. 어느 할 일인지 애매하면 동작하지 말고 되묻는다. 할 수 없는 일은 했다고 말하지 않는다.
    """ }

    private static let codeRules = """
    - claude_code: prompt. 코드를 짜거나 고치는 등 개발 작업을 맡길 때만 쓴다. prompt에는 사용자의 요청을 빠짐없이 옮긴다. 코드 작업 세션이 있으면 "거기에 ~도 해 줘" 같은 이어지는 말도 claude_code다. reply는 "시작할게요"처럼 말한다.
    - stop_code: 진행 중인 코딩 작업 멈추기
    """

    static func context(for message: String, store: Store) -> String {
        let now = Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "yyyy-MM-dd (EEEE) HH:mm"
        let open = (store.todayTasks + store.upcomingTasks).map {
            "- id=\($0.id) \($0.day) \($0.time ?? "") \($0.title)\($0.done ? " [완료]" : "")"
        }.joined(separator: "\n")
        let history = store.chat.suffix(12).map { ($0.fromUser ? "사용자: " : "자비스: ") + $0.text }.joined(separator: "\n")
        return """
        지금: \(f.string(from: now))
        할 일 목록:
        \(open.isEmpty ? "(없음)" : open)
        최근 대화:
        \(history.isEmpty ? "(없음)" : history)
        코드 작업 세션: \(CodeRunner.shared.hasSession ? "있음 (마지막 요청: \(CodeRunner.shared.lastRequest ?? ""))" : "없음")\(CodeRunner.shared.running ? " 진행 중" : "")
        이번 말: \(message)
        """
    }

    static func ask(_ prompt: String, folder: URL) throws -> Answer {
        guard let path = claudePath else { throw Failure(message: "Claude Code를 찾지 못했어요. 설치 후 터미널에서 claude를 한 번 로그인해 주세요.") }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["-p", "--model", "haiku", "--tools", "", "--strict-mcp-config",
                             "--setting-sources", "", "--disable-slash-commands", "--no-session-persistence",
                             "--output-format", "json", "--system-prompt", system, "--json-schema", schema]
        process.currentDirectoryURL = folder
        process.environment = environment

        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        input.fileHandleForWriting.write(Data(prompt.utf8))
        try input.fileHandleForWriting.close()

        let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: timeout)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()

        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else {
            throw Failure(message: "Claude 응답을 받지 못했어요. 인터넷 연결과 claude 로그인을 확인해 주세요.")
        }
        if envelope.is_error != true, let answer = envelope.structured_output { return answer }
        throw Failure(message: envelope.result ?? "Claude가 요청을 처리하지 못했어요.")
    }

    /// 말한 대로 하지 못한 일이 있으면 대답 대신 보여 줄 이유를 돌려준다.
    @discardableResult
    static func apply(_ actions: [Action], store: Store) -> String? {
        var problem: String?
        if actions.contains(where: { $0.type.hasSuffix("_task") }) { store.remember() }
        for a in actions {
            switch a.type {
            case "add_task":
                let day = a.date.flatMap { Day.date($0) == nil ? nil : $0 } ?? Day.today
                store.add(a.title ?? "", day: day, time: a.time?.isEmpty == false ? a.time : nil)
            case "complete_task": store.setDone(a.id ?? "", true)
            case "delete_task": store.delete(a.id ?? "")
            case "update_task": store.update(a.id ?? "", title: a.title, day: a.date, time: a.time)
            case "undo": store.undo()
            case "open_app":
                if let name = a.name { _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/open"), arguments: ["-a", name]) }
            case "open_url":
                if let s = a.url, let url = URL(string: s), ["http", "https"].contains(url.scheme) { NSWorkspace.shared.open(url) }
            case "claude_code" where canCode:
                problem = CodeRunner.shared.run(a.prompt ?? "", folder: store.projectFolder)
            case "stop_code": CodeRunner.shared.stop()
            default: break
            }
        }
        return problem
    }
}

enum ClaudeCode {
    private static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// 터미널에서 대화형 Claude Code를 연다. 파일 수정 등은 Claude Code가 터미널에서 허락을 구한다.
    static func launch(prompt: String, folder: String) {
        guard let claude = Brain.claudePath else { return }
        let base = Store.shared.folder
        let id = UUID().uuidString
        let script = base.appendingPathComponent("claude-\(id).command")
        let promptFile = base.appendingPathComponent("prompt-\(id).txt")

        var lines = ["#!/bin/zsh", "rm -- \"$0\"", "cd -- \(quote(folder)) || exit 1"]
        if prompt.isEmpty {
            lines.append("exec \(quote(claude)) --permission-mode default")
        } else {
            try? prompt.write(to: promptFile, atomically: true, encoding: .utf8)
            lines.append("PROMPT=\"$(cat \(quote(promptFile.path)))\"")
            lines.append("rm -- \(quote(promptFile.path))")
            lines.append("exec \(quote(claude)) --permission-mode default -- \"$PROMPT\"")
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: script, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        NSWorkspace.shared.open(script)
    }
}
