import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

private let accent = Color(red: 0.36, green: 0.36, blue: 0.84)
private let cardFill = Color.primary.opacity(0.055)

private extension View {
    func card(padding: CGFloat = 12) -> some View {
        self.padding(padding).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(cardFill))
    }
}

/// 둥근 알약 모양 버튼
private struct Pill: ButtonStyle {
    var filled = false
    var wide = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, wide ? 10 : 6)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(Capsule().fill(filled ? accent : Color.primary.opacity(0.08)))
            .foregroundColor(filled ? .white : .primary)
            .contentShape(Capsule())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
    }
}

private struct RoundButton: View {
    let symbol: String
    var filled = true
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 30, height: 30)
                .background(Circle().fill(filled ? accent : Color.primary.opacity(0.08)))
                .foregroundColor(filled ? .white : accent)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
    }
}

private struct EmptyState: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundColor(accent.opacity(0.8))
            Text(text).font(.system(size: 12)).foregroundColor(.secondary).multilineTextAlignment(.center).lineSpacing(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PanelView: View {
    @ObservedObject var store = Store.shared
    var send: (String) -> Void = { _ in }
    var toggleVoice: () -> Void = {}

    private let tabs = [("sun.max", "오늘"), ("calendar", "예정"), ("sparkles", "자비스"),
                        ("chevron.left.forwardslash.chevron.right", "코드"), ("gearshape", "설정")]

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 12)
            Group {
                switch store.tab {
                case 0: TodayView()
                case 1: UpcomingView()
                case 2: ChatView(send: send, toggleVoice: toggleVoice)
                case 3: CodeView()
                default: SettingsView()
                }
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity, alignment: .top)
            tabBar
        }
        .frame(width: store.panelFrame.width, height: store.panelFrame.height)
        .overlay(alignment: store.panelOnRight ? .topTrailing : .topLeading) { ResizeHandle() }
        .tint(accent)
    }

    private var header: some View {
        let today = store.todayTasks
        let done = today.filter(\.done).count
        let (title, subtitle): (String, String) = switch store.tab {
        case 0: (Day.label(store.today), today.isEmpty ? "할 일을 적어 보세요"
                 : done == today.count ? "오늘 할 일을 모두 끝냈어요 🎉" : "\(today.count - done)개 남았어요")
        case 1: ("예정", "\(store.upcomingTasks.count)개의 일이 기다려요")
        case 2: ("자비스", "⌥ Space 로 어디서든 부를 수 있어요")
        case 3: ("Claude Code", "파일 읽기와 수정까지 할 수 있어요")
        default: ("설정", "내 비서 꾸미기")
        }
        return HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 20, weight: .bold, design: .rounded))
                Text(subtitle).font(.system(size: 12)).foregroundColor(.secondary)
            }
            Spacer()
            if store.tab == 0 && !today.isEmpty {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 5)
                    Circle().trim(from: 0, to: Double(done) / Double(today.count))
                        .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(done)/\(today.count)").font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .frame(width: 42, height: 42)
            }
        }
        .frame(height: 44)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            // 3번은 코드 탭
            ForEach(tabs.indices.filter { $0 != 3 || store.developer }, id: \.self) { i in
                Button { store.tab = i } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tabs[i].0).font(.system(size: 15, weight: .medium)).frame(height: 18)
                        Text(tabs[i].1).font(.system(size: 10, weight: .medium))
                    }
                    .foregroundColor(store.tab == i ? accent : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8).padding(.top, 2).padding(.bottom, 4)
        .overlay(alignment: .top) { Divider() }
    }
}

/// 위쪽 모서리를 끌어 패널 크기를 바꾼다
private struct ResizeHandle: View {
    @ObservedObject var store = Store.shared
    /// 끌기 시작할 때의 마우스 위치와 패널 크기
    @State private var start: (mouse: NSPoint, size: CGSize)?

    var body: some View {
        Image(systemName: store.panelOnRight ? "arrow.up.right" : "arrow.up.left")
            .font(.system(size: 9, weight: .bold))
            .foregroundColor(.secondary)
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
            .help("끌어서 크기 조절")
            .onHover { if $0 { NSCursor.openHand.push() } else { NSCursor.pop() } }
            // 끄는 동안 패널이 움직이므로 화면 기준 마우스 위치로 계산한다
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    let mouse = NSEvent.mouseLocation
                    guard let from = start else {
                        start = (mouse, store.panelFrame)
                        return
                    }
                    let dx = mouse.x - from.mouse.x, dy = mouse.y - from.mouse.y
                    let tallest = max(420, (NSScreen.main?.visibleFrame.height ?? 800) - 40)
                    store.panelFrame = CGSize(
                        width: min(max(from.size.width + (store.panelOnRight ? dx : -dx), 300), 720),
                        height: min(max(from.size.height + dy, 420), tallest))
                }
                .onEnded { _ in start = nil })
    }
}

private struct TaskRow: View {
    let task: TaskItem
    var showDay = false
    @ObservedObject var store = Store.shared
    @State private var hovering = false

    private var overdue: Bool { !task.done && task.day < store.today }

    var body: some View {
        HStack(spacing: 10) {
            Button { store.toggle(task.id) } label: {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19, weight: .light))
                    .foregroundColor(task.done ? accent : .secondary)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title).font(.system(size: 13, weight: .medium))
                    .strikethrough(task.done).foregroundColor(task.done ? .secondary : .primary)
                if showDay || task.time != nil || overdue {
                    HStack(spacing: 6) {
                        if overdue { Text("밀림 · " + Day.label(task.day)).foregroundColor(.orange) }
                        else if showDay { Text(Day.label(task.day)) }
                        if let time = task.time { Label(time, systemImage: "bell") }
                    }
                    .font(.system(size: 11)).foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 0)
            Button { store.delete(task.id) } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).frame(width: 18, height: 18)
            }
            .buttonStyle(.plain).foregroundColor(.secondary).opacity(hovering ? 1 : 0).help("삭제")
        }
        .card(padding: 10)
        .onHover { hovering = $0 }
    }
}

private struct TaskList: View {
    let tasks: [TaskItem]
    var showDay = false

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(tasks) { TaskRow(task: $0, showDay: showDay) }
            }
            .padding(.bottom, 8)
        }
    }
}

/// 제목, (선택) 날짜, (선택) 알림 시간을 받는 입력 카드
private struct AddBar: View {
    var pickDay: Bool
    @State private var title = ""
    @State private var day = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var useTime = false
    @State private var showCalendar = false
    @State private var time = Date()

    private var empty: Bool { title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField(pickDay ? "나중에 할 일" : "오늘 할 일", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .onSubmit(add)
                RoundButton(symbol: "plus", action: add).disabled(empty)
            }
            HStack(spacing: 8) {
                if pickDay {
                    Button { showCalendar = true } label: { Label(Day.label(Day.string(day)), systemImage: "calendar") }
                        .buttonStyle(Pill())
                        .popover(isPresented: $showCalendar) {
                            DatePicker("", selection: $day, in: Date()..., displayedComponents: .date)
                                .datePickerStyle(.graphical).labelsHidden().padding(10)
                        }
                }
                Button { useTime.toggle() } label: { Label("알림", systemImage: useTime ? "bell.fill" : "bell") }
                    .buttonStyle(Pill(filled: useTime))
                if useTime {
                    DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.field).labelsHidden().fixedSize()
                }
                Spacer(minLength: 0)
            }
        }
        .card()
    }

    private func add() {
        Store.shared.add(title, day: pickDay ? Day.string(day) : Day.today, time: useTime ? Day.time(time) : nil)
        title = ""
    }
}

private struct TodayView: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        VStack(spacing: 10) {
            AddBar(pickDay: false)
            if store.todayTasks.isEmpty {
                EmptyState(symbol: "checklist", text: "오늘 할 일이 없어요")
            } else {
                TaskList(tasks: store.todayTasks)
            }
        }
    }
}

private struct UpcomingView: View {
    @ObservedObject var store = Store.shared

    var body: some View {
        VStack(spacing: 10) {
            AddBar(pickDay: true)
            if store.upcomingTasks.isEmpty {
                EmptyState(symbol: "calendar.badge.plus", text: "예정된 일이 없어요")
            } else {
                TaskList(tasks: store.upcomingTasks, showDay: true)
            }
        }
    }
}

private struct ChatView: View {
    var send: (String) -> Void
    var toggleVoice: () -> Void
    @ObservedObject var store = Store.shared
    @State private var text = ""

    var body: some View {
        VStack(spacing: 10) {
            if store.chat.isEmpty {
                EmptyState(symbol: "waveform", text: "이렇게 말해 보세요\n\n“내일 3시에 치과 추가해 줘”\n“보고서 다 했어”\n“사파리 열어 줘”")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(store.chat) { line in
                                Text(line.text)
                                    .font(.system(size: 13))
                                    .textSelection(.enabled)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(line.fromUser ? accent : cardFill))
                                    .foregroundColor(line.fromUser ? .white : .primary)
                                    .frame(maxWidth: .infinity, alignment: line.fromUser ? .trailing : .leading)
                                    .id(line.id)
                            }
                            if store.busy { ProgressView().controlSize(.small).frame(maxWidth: .infinity, alignment: .leading) }
                        }
                    }
                    .onChange(of: store.chat.count) { if let last = store.chat.last { proxy.scrollTo(last.id) } }
                    .onAppear { if let last = store.chat.last { proxy.scrollTo(last.id) } }
                }
            }
            HStack(spacing: 8) {
                RoundButton(symbol: "mic.fill", filled: false, action: toggleVoice).help("음성 명령 (⌥ Space)")
                TextField("자비스에게 말하기", text: $text)
                    .textFieldStyle(.plain)
                    .onSubmit(submit)
                RoundButton(symbol: "arrow.up", action: submit).disabled(store.busy || text.isEmpty)
            }
            .padding(6)
            .background(Capsule().fill(cardFill))
            .padding(.bottom, 10)
        }
    }

    private func submit() {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !store.busy else { return }
        text = ""
        send(message)
    }
}

private struct CodeView: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var code = CodeRunner.shared
    @State private var prompt = ""
    @State private var problem: String?

    var body: some View {
        if store.pickingFolder {
            FolderPicker { problem = nil }
        } else {
            main
        }
    }

    private var main: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill").foregroundColor(accent)
                Text((store.projectFolder as NSString).abbreviatingWithTildeInPath)
                    .font(.system(size: 12)).lineLimit(1).truncationMode(.head)
                Spacer(minLength: 0)
                Button("바꾸기") { store.pickingFolder = true }.buttonStyle(Pill()).disabled(code.running)
            }
            .card(padding: 10)

            if code.log.isEmpty {
                EmptyState(symbol: "chevron.left.forwardslash.chevron.right",
                           text: CodeRunner.problem(with: store.projectFolder)
                               ?? "맡길 일을 적어 주세요\n\n명령 실행은 하지 않고\n이 폴더의 파일만 고쳐요")
            } else {
                logView
            }

            HStack {
                if code.running {
                    ProgressView().controlSize(.small)
                    Text("작업 중…").font(.system(size: 11)).foregroundColor(.secondary)
                } else if !code.log.isEmpty {
                    Button("새 대화") { code.reset() }.buttonStyle(Pill())
                }
                Spacer()
                Button { ClaudeCode.launch(prompt: "", folder: store.projectFolder) } label: {
                    Label("터미널", systemImage: "terminal")
                }
                .buttonStyle(Pill()).help("터미널에서 Claude Code 열기")
            }
            if let problem { Text(problem).font(.system(size: 11)).foregroundColor(.orange) }

            HStack(spacing: 8) {
                TextField(code.hasSession ? "이어서 시키기" : "맡길 일", text: $prompt, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...4)
                    .padding(.leading, 10)
                    .onSubmit(submit)
                if code.running {
                    RoundButton(symbol: "stop.fill") { code.stop() }.help("멈추기")
                } else {
                    RoundButton(symbol: "arrow.up", action: submit).disabled(prompt.isEmpty)
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 21, style: .continuous).fill(cardFill))
            .padding(.bottom, 10)
        }
    }

    private var logView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(code.log) { line in row(line).id(line.id) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: code.log.count) { if let last = code.log.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            .onAppear { if let last = code.log.last { proxy.scrollTo(last.id, anchor: .bottom) } }
        }
    }

    @ViewBuilder private func row(_ line: CodeRunner.Line) -> some View {
        switch line.kind {
        case .user:
            Text(line.text).font(.system(size: 13))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(accent))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .text:
            Text(LocalizedStringKey(line.text)).font(.system(size: 12)).textSelection(.enabled).card(padding: 10)
        case .tool:
            Text(line.text).font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
        case .error:
            Text(line.text).font(.system(size: 12)).foregroundColor(.orange)
        }
    }

    private func submit() {
        guard !prompt.isEmpty, !code.running else { return }
        problem = code.run(prompt, folder: store.projectFolder)
        if problem == nil { prompt = "" }
    }
}

/// Finder 창 없이 패널 안에서 작업 폴더를 고른다.
private struct FolderPicker: View {
    var onPick: () -> Void
    @ObservedObject var store = Store.shared
    @State private var current = URL(fileURLWithPath: Store.shared.projectFolder)
    @State private var folders: [URL] = []
    @State private var readable = true
    @State private var search = ""

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                RoundButton(symbol: "chevron.left", filled: false) { open(current.deletingLastPathComponent()) }
                    .disabled(current.path == "/").help("위 폴더")
                Text((current.path as NSString).abbreviatingWithTildeInPath)
                    .font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.head)
                Spacer(minLength: 0)
                Button("취소") { store.pickingFolder = false }.buttonStyle(Pill())
            }
            TextField("이 안에서 이름 검색", text: $search)
                .textFieldStyle(.plain).font(.system(size: 13))
                .card(padding: 9)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    let recent = store.recentFolders.filter { FileManager.default.fileExists(atPath: $0) }
                    if search.isEmpty && !recent.isEmpty {
                        caption("최근")
                        ForEach(recent, id: \.self) { path in
                            row(URL(fileURLWithPath: path), symbol: "clock", name: (path as NSString).abbreviatingWithTildeInPath)
                        }
                        caption("하위 폴더")
                    }
                    let shown = folders.filter { search.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(search) }
                    ForEach(shown, id: \.self) { row($0, symbol: "folder.fill", name: $0.lastPathComponent) }
                    if shown.isEmpty {
                        Text(!readable ? "이 폴더를 볼 수 없어요. 시스템 설정의 개인정보 보호에서 파일 및 폴더 접근을 허용해 주세요."
                             : search.isEmpty ? "하위 폴더가 없어요" : "찾는 폴더가 없어요")
                            .font(.system(size: 12)).foregroundColor(.secondary).padding(.vertical, 8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button("이 폴더 선택") { pick(current) }
                .buttonStyle(Pill(filled: true, wide: true))
                .disabled(CodeRunner.problem(with: current.path) != nil)
                .padding(.bottom, 10)
        }
        .onAppear {
            // 지금 폴더의 형제들이 보이도록 한 단계 위에서 시작한다
            let start = URL(fileURLWithPath: store.projectFolder)
            open(start.path == NSHomeDirectory() ? start : start.deletingLastPathComponent())
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary).padding(.top, 4)
    }

    /// 이름을 누르면 안으로 들어가고, 선택을 누르면 작업 폴더가 된다
    private func row(_ url: URL, symbol: String, name: String) -> some View {
        HStack(spacing: 8) {
            Button { open(url) } label: {
                HStack(spacing: 8) {
                    Image(systemName: symbol).foregroundColor(accent).frame(width: 16)
                    Text(name).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if CodeRunner.problem(with: url.path) == nil {
                Button("선택") { pick(url) }.buttonStyle(Pill())
            }
        }
        .card(padding: 7)
    }

    private func open(_ url: URL) {
        current = url
        search = ""
        let contents = try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])
        readable = contents != nil
        folders = (contents ?? []).filter {
            let v = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            return v?.isDirectory == true && v?.isPackage != true
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func pick(_ url: URL) {
        store.projectFolder = url.path
        store.pickingFolder = false
        onPick()
    }
}

private struct SettingsView: View {
    @ObservedObject var store = Store.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError = ""

    var body: some View {
        ScrollView {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                row("코드 기능 (개발자용)", $store.developer)
                Text("끄면 코드 탭을 숨기고, 자비스도 코딩 작업을 하지 않아요")
                    .font(.system(size: 11)).foregroundColor(.secondary)
            }
            .card()
            .onChange(of: store.developer) {
                if !store.developer {
                    CodeRunner.shared.stop()
                    store.pickingFolder = false
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("화면 크기").font(.system(size: 13, weight: .semibold))
                Text("창 위쪽 모서리의 화살표를 끌면 늘어나요")
                    .font(.system(size: 11)).foregroundColor(.secondary)
                Button("기본 크기로") { store.panelFrame = Store.panelDefault }.buttonStyle(Pill())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()

            VStack(alignment: .leading, spacing: 10) {
                Text("캐릭터").font(.system(size: 13, weight: .semibold))
                HStack {
                    Button("이미지로 바꾸기") { chooseImage() }.buttonStyle(Pill(filled: true))
                    Button("졸라맨으로") { store.resetCharacter() }.buttonStyle(Pill())
                        .disabled(store.characterImage == nil)
                }
                Text("이미지를 캐릭터 위에 끌어다 놓아도 바뀌어요")
                    .font(.system(size: 11)).foregroundColor(.secondary)
                HStack(spacing: 8) {
                    Image(systemName: "figure.stand").font(.system(size: 11))
                    Slider(value: $store.size, in: 0.6...2.0)
                    Image(systemName: "figure.stand").font(.system(size: 18))
                }
                .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("돌아다니기").font(.system(size: 13, weight: .semibold))
                Picker("돌아다니기", selection: $store.roam) {
                    Text("끄기").tag(0)
                    Text("바닥만").tag(1)
                    Text("화면 전체").tag(2)
                }
                .pickerStyle(.segmented).labelsHidden()
                if store.roam != 0 && store.characterImage != nil && !store.isAnimated {
                    HStack(spacing: 8) {
                        Text("다리 길이").font(.system(size: 11)).foregroundColor(.secondary)
                        Slider(value: $store.legs, in: 0...0.35)
                    }
                }
            }
            .card()

            VStack(spacing: 10) {
                row("음성으로 대답하기", $store.speakReplies)
                if store.speakReplies {
                    HStack {
                        Text("목소리").font(.system(size: 13))
                        Spacer()
                        Picker("목소리", selection: $store.voice) {
                            Text("선희 (여성)").tag("ko-KR-SunHiNeural")
                            Text("인준 (남성)").tag("ko-KR-InJoonNeural")
                            Text("현수 (남성)").tag("ko-KR-HyunsuMultilingualNeural")
                            Text("시스템 음성").tag("system")
                        }
                        .labelsHidden().fixedSize()
                    }
                    if store.voice != "system" {
                        Text(Voice.edgeTTS == nil ? "edge-tts가 설치돼 있지 않아 시스템 음성으로 말해요"
                             : "대답 문장이 마이크로소프트로 전송돼요")
                            .font(.system(size: 11)).foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    row("대화 모드 (이어서 듣기)", $store.conversation)
                }
                Divider()
                row("로그인할 때 자동 실행", Binding(get: { launchAtLogin }, set: setLogin))
                if !loginError.isEmpty { Text(loginError).font(.caption).foregroundColor(.red) }
            }
            .card()

            Button("Ma Manager 종료") { NSApp.terminate(nil) }
                .buttonStyle(Pill(wide: true))
                .padding(.bottom, 10)
        }
        }
    }

    private func row(_ title: String, _ value: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            Toggle(title, isOn: value).toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = ""
        } catch {
            loginError = "설정하지 못했어요: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { store.setCharacter(from: url) }
    }
}
