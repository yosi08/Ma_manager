import AppKit
import Combine

struct TaskItem: Codable, Identifiable, Equatable {
    var id = String(UUID().uuidString.prefix(8)).lowercased()
    var title: String
    var day: String          // yyyy-MM-dd
    var time: String? = nil  // HH:mm
    var done = false
    var doneDay: String? = nil
    var reminded = false
}

struct ChatLine: Identifiable {
    let id = UUID()
    let fromUser: Bool
    let text: String
}

enum Mood { case idle, listening, thinking, talking, dragging, happy }

enum Day {
    static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }
    static func string(_ date: Date) -> String { formatter("yyyy-MM-dd").string(from: date) }
    static func time(_ date: Date) -> String { formatter("HH:mm").string(from: date) }
    static func date(_ day: String) -> Date? { formatter("yyyy-MM-dd").date(from: day) }
    static var today: String { string(Date()) }
    static func label(_ day: String) -> String {
        guard let d = date(day) else { return day }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 (E)"
        return f.string(from: d)
    }
}

final class Store: ObservableObject {
    static let shared = Store()

    let folder: URL
    private var tasksFile: URL { folder.appendingPathComponent("tasks.json") }
    private var imageFile: URL { folder.appendingPathComponent("character.img") }

    @Published var tasks: [TaskItem] = [] { didSet { save() } }
    @Published var today = Day.today
    @Published var characterImage: NSImage? { didSet { legShape = characterImage.map(LegShape.measure) } }
    private(set) var legShape: LegShape?
    /// 움직이는 GIF는 자르지 않고 그대로 보여 준다
    private(set) var isAnimated = false
    private static func animated(_ data: Data) -> Bool {
        (CGImageSourceCreateWithData(data as CFData, nil).map(CGImageSourceGetCount) ?? 0) > 1
    }
    /// 지금 걷는 중인지와 방향 (1 오른쪽, -1 왼쪽)
    @Published var walking = false
    var facing = 1.0
    @Published var mood: Mood = .idle
    @Published var chat: [ChatLine] = []
    @Published var busy = false
    @Published var tab = 0

    @Published var speakReplies: Bool { didSet { UserDefaults.standard.set(speakReplies, forKey: "speakReplies") } }
    @Published var voice: String { didSet { UserDefaults.standard.set(voice, forKey: "voice") } }
    @Published var conversation: Bool { didSet { UserDefaults.standard.set(conversation, forKey: "conversation") } }
    @Published var size: Double { didSet { UserDefaults.standard.set(size, forKey: "size") } }
    /// 모서리를 끌어 바꾸는 패널 크기
    static let panelDefault = CGSize(width: 340, height: 480)
    @Published var panelFrame: CGSize {
        didSet {
            UserDefaults.standard.set(panelFrame.width, forKey: "panelWidth")
            UserDefaults.standard.set(panelFrame.height, forKey: "panelHeight")
        }
    }
    /// 패널이 캐릭터 오른쪽에 열렸으면 손잡이를 오른쪽 위에 둔다
    @Published var panelOnRight = false
    @Published var projectFolder: String {
        didSet {
            UserDefaults.standard.set(projectFolder, forKey: "projectFolder")
            // 바로 전에 쓰던 폴더들을 최근 목록에 남긴다
            recentFolders = Array(([oldValue] + recentFolders.filter { $0 != oldValue })
                .filter { $0 != projectFolder && $0 != NSHomeDirectory() }.prefix(4))
        }
    }
    @Published var recentFolders: [String] { didSet { UserDefaults.standard.set(recentFolders, forKey: "recentFolders") } }
    @Published var pickingFolder = false
    /// 끄면 코드 탭과 코딩 명령을 숨긴다
    @Published var developer: Bool { didSet { UserDefaults.standard.set(developer, forKey: "developer") } }

    /// 0 끄기, 1 바닥만, 2 화면 전체
    @Published var roam: Int { didSet { UserDefaults.standard.set(roam, forKey: "roam") } }
    @Published var legs: Double { didSet { UserDefaults.standard.set(legs, forKey: "legs") } }

    private var undoSnapshot: [TaskItem]?

    private init() {
        let env = ProcessInfo.processInfo.environment["MAMANAGER_DIR"]
        folder = env.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("MaManager")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let defaults = UserDefaults.standard
        speakReplies = defaults.object(forKey: "speakReplies") as? Bool ?? true
        voice = defaults.string(forKey: "voice") ?? "ko-KR-SunHiNeural"
        conversation = defaults.object(forKey: "conversation") as? Bool ?? true
        size = defaults.object(forKey: "size") as? Double ?? 1.0
        roam = defaults.integer(forKey: "roam")
        panelFrame = CGSize(width: defaults.object(forKey: "panelWidth") as? Double ?? Self.panelDefault.width,
                            height: defaults.object(forKey: "panelHeight") as? Double ?? Self.panelDefault.height)
        developer = defaults.object(forKey: "developer") as? Bool ?? true
        legs = defaults.object(forKey: "legs") as? Double ?? 0.13
        recentFolders = defaults.stringArray(forKey: "recentFolders") ?? []
        projectFolder = defaults.string(forKey: "projectFolder") ?? NSHomeDirectory()

        if let data = try? Data(contentsOf: tasksFile) {
            if let saved = try? JSONDecoder().decode([TaskItem].self, from: data) {
                tasks = saved
            } else {
                // 읽지 못한 파일은 덮어쓰기 전에 따로 보관한다
                try? data.write(to: folder.appendingPathComponent("tasks.broken-\(Int(Date().timeIntervalSince1970)).json"))
            }
        }
        characterImage = NSImage(contentsOf: imageFile)
        legShape = characterImage.map(LegShape.measure)
        isAnimated = (try? Data(contentsOf: imageFile)).map(Self.animated) ?? false
    }

    private func save() {
        if let data = try? JSONEncoder().encode(tasks) {
            try? data.write(to: tasksFile, options: .atomic)
        }
    }

    // MARK: 할 일

    var todayTasks: [TaskItem] {
        tasks.filter { $0.done ? $0.doneDay == today : $0.day <= today }
            .sorted { ($0.done ? 1 : 0, $0.day, $0.time ?? "99") < ($1.done ? 1 : 0, $1.day, $1.time ?? "99") }
    }

    var upcomingTasks: [TaskItem] {
        tasks.filter { !$0.done && $0.day > today }
            .sorted { ($0.day, $0.time ?? "99") < ($1.day, $1.time ?? "99") }
    }

    func add(_ title: String, day: String, time: String? = nil) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        var item = TaskItem(title: title, day: day, time: time)
        item.reminded = isPast(item)
        tasks.append(item)
    }

    func toggle(_ id: String) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        setDone(id, !tasks[i].done)
    }

    func setDone(_ id: String, _ done: Bool) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].done = done
        tasks[i].doneDay = done ? Day.today : nil
        if done { flash(.happy) }
    }

    func delete(_ id: String) {
        tasks.removeAll { $0.id == id }
    }

    func update(_ id: String, title: String?, day: String?, time: String?) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = tasks[i]
        if let title, !title.isEmpty { item.title = title }
        if let day, Day.date(day) != nil { item.day = day }
        if let time, !time.isEmpty { item.time = time }
        item.reminded = isPast(item)
        tasks[i] = item
    }

    func remember() { undoSnapshot = tasks }
    func undo() {
        if let undoSnapshot { tasks = undoSnapshot }
        undoSnapshot = nil
    }

    private func isPast(_ item: TaskItem) -> Bool {
        guard let time = item.time else { return false }
        return (item.day, time) < (Day.today, Day.time(Date()))
    }

    /// 알림 시간이 된 일들을 돌려주고 알림 완료로 표시한다.
    func dueReminders() -> [TaskItem] {
        today = Day.today
        let now = Day.time(Date())
        var due: [TaskItem] = []
        for i in tasks.indices {
            let t = tasks[i]
            guard !t.done, !t.reminded, let time = t.time, (t.day, time) <= (today, now) else { continue }
            tasks[i].reminded = true
            due.append(tasks[i])
        }
        return due
    }

    // MARK: 캐릭터

    @discardableResult
    func setCharacter(from url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url), let image = NSImage(data: data) else { return false }
        try? data.write(to: imageFile, options: .atomic)
        characterImage = image
        isAnimated = Self.animated(data)
        flash(.happy)
        return true
    }

    func resetCharacter() {
        try? FileManager.default.removeItem(at: imageFile)
        characterImage = nil
    }

    func flash(_ m: Mood) {
        mood = m
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            if self?.mood == m { self?.mood = .idle }
        }
    }
}
