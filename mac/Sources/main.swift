import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

struct BubbleView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundColor(.black)
            .padding(10)
            .frame(width: 240)
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(0.6), lineWidth: 1.5))
            .padding(2)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSMenuDelegate {
    private let store = Store.shared
    private var character: NSPanel!
    private var bubble: NSPanel!
    private var anchor: NSPanel!
    private var panelClosedAt = Date.distantPast
    private var pressedWhileOpen = false
    private var position = NSPoint.zero
    private var destination: NSPoint?
    private var restUntil = Date.distantPast
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    private var bubbleTimer: Timer?
    /// 음성으로 시작한 대화 중인지. 대답이 끝나면 다시 듣는다.
    private var conversing = false
    private var cancellables: Set<AnyCancellable> = []
    private var hotKey: EventHotKeyRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()
        makeCharacter()
        makeStatusItem()
        registerHotKey()

        popover.behavior = .transient
        popover.animates = false  // 끌어서 크기를 바꿀 때 밀리지 않게
        popover.delegate = self
        let controller = NSHostingController(rootView: PanelView(
            send: { [weak self] in
                self?.conversing = false
                self?.handle($0)
            },
            toggleVoice: { [weak self] in self?.toggleVoice() }))
        // 설정에서 화면 크기를 바꾸면 열린 패널도 바로 따라간다
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller

        Voice.shared.onSpeechEnd = { [weak self] in
            guard let self else { return }
            if self.store.mood == .talking { self.store.mood = .idle }
            guard self.conversing, self.store.conversation else { return }
            // 스피커 소리의 끝자락을 듣지 않도록 잠깐 쉰다
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if self.conversing && !Voice.shared.listening && !self.store.busy { self.listen(followUp: true) }
            }
        }
        CodeRunner.shared.onFinish = { [weak self] message in
            guard let self else { return }
            self.store.flash(.happy)
            NSSound(named: "Glass")?.play()
            if Voice.shared.listening { return }
            if !self.popover.isShown { self.say(message, speak: true) }
        }
        store.$size.dropFirst().sink { [weak self] in self?.resize($0) }.store(in: &cancellables)

        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.checkReminders() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.greet() }
        let walker = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.wander() }
        RunLoop.main.add(walker, forMode: .common)
    }

    /// 실행 중인 앱을 Spotlight나 Finder에서 다시 열면 숨긴 캐릭터를 꺼낸다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        character.orderFrontRegardless()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        CodeRunner.shared.stop()
    }

    // MARK: 창

    private func makePanel(_ rect: NSRect) -> NSPanel {
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }

    private func characterSize(_ scale: Double) -> NSSize { NSSize(width: 120 * scale, height: 170 * scale) }

    private func makeCharacter() {
        let size = characterSize(store.size)
        character = makePanel(NSRect(origin: .zero, size: size))
        let host = CharacterHostView(frame: NSRect(origin: .zero, size: size))
        let content = NSHostingView(rootView: CharacterView())
        content.sizingOptions = []
        content.frame = host.bounds
        content.autoresizingMask = [.width, .height]
        host.addSubview(content)
        host.onPress = { [weak self] in
            // 바깥을 누르면 창이 먼저 닫히므로, 방금 닫혔는지도 함께 본다
            guard let self else { return }
            self.pressedWhileOpen = self.popover.isShown || Date().timeIntervalSince(self.panelClosedAt) < 0.2
        }
        host.onClick = { [weak self] in self?.togglePanel() }
        host.onMoved = { [weak self] in self?.moved() }
        host.menuProvider = { [weak self] in self?.makeMenu() ?? NSMenu() }
        character.contentView = host
        // 선 사이의 투명한 곳을 눌러도 캐릭터가 잡히게 한다 (보이는 바탕 없이)
        character.ignoresMouseEvents = false

        anchor = makePanel(.zero)
        anchor.ignoresMouseEvents = true
        anchor.contentView = NSView()

        let saved = UserDefaults.standard.string(forKey: "origin").map(NSPointFromString)
        if let saved, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(NSRect(origin: saved, size: size)) }) {
            character.setFrameOrigin(saved)
        } else {
            resetPosition()
        }
        character.orderFrontRegardless()

        bubble = makePanel(.zero)
        bubble.ignoresMouseEvents = true
    }

    @objc private func resetPosition() {
        guard let screen = NSScreen.main else { return }
        let f = screen.visibleFrame
        character.setFrameOrigin(NSPoint(x: f.maxX - character.frame.width - 40, y: f.minY + 20))
        character.orderFrontRegardless()
        moved()
    }

    private func moved() {
        destination = nil
        restUntil = Date().addingTimeInterval(3)
        UserDefaults.standard.set(NSStringFromPoint(character.frame.origin), forKey: "origin")
        placeBubble()
        if popover.isShown { popover.performClose(nil) }
    }

    private func resize(_ scale: Double) {
        var frame = character.frame
        let size = characterSize(scale)
        frame.origin.x += (frame.width - size.width) / 2
        frame.size = size
        character.setFrame(frame, display: true)
    }

    // MARK: 돌아다니기

    private func wander() {
        let free = store.roam != 0 && character.isVisible && !popover.isShown && !Voice.shared.listening
            && store.mood == .idle && NSEvent.pressedMouseButtons == 0
            && !character.frame.contains(NSEvent.mouseLocation)  // 마우스를 올리면 멈춘다
        guard free, Date() >= restUntil, let screen = character.screen ?? NSScreen.main else {
            stopWalking()
            return
        }
        let area = screen.visibleFrame, size = character.frame.size
        if !store.walking { position = character.frame.origin }
        if destination == nil {
            let x = Double.random(in: area.minX...max(area.minX, area.maxX - size.width))
            let y = store.roam == 1 ? area.minY : Double.random(in: area.minY...max(area.minY, area.maxY - size.height))
            destination = NSPoint(x: x, y: y)
        }
        guard let goal = destination else { return }
        let dx = goal.x - position.x, dy = goal.y - position.y, distance = hypot(dx, dy)
        let stride = 70 * store.size / 30
        if distance <= stride {
            character.setFrameOrigin(goal)
            destination = nil
            restUntil = Date().addingTimeInterval(.random(in: 0.5...2.5))
            stopWalking()
        } else {
            position.x += dx / distance * stride
            position.y += dy / distance * stride
            if abs(dx) > 1 { store.facing = dx > 0 ? 1 : -1 }
            if !store.walking { store.walking = true }
            character.setFrameOrigin(position)
        }
        if bubble.isVisible { placeBubble() }
    }

    private func stopWalking() {
        guard store.walking else { return }
        store.walking = false
        UserDefaults.standard.set(NSStringFromPoint(character.frame.origin), forKey: "origin")
    }

    // MARK: 말풍선

    private func say(_ text: String, speak: Bool = false, seconds: TimeInterval? = nil) {
        let view = NSHostingView(rootView: BubbleView(text: text))
        view.setFrameSize(view.fittingSize)
        bubble.contentView = view
        bubble.setContentSize(view.fittingSize)
        placeBubble()
        bubble.orderFrontRegardless()

        bubbleTimer?.invalidate()
        let duration = seconds ?? min(20, 4 + Double(text.count) * 0.12)
        bubbleTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.bubble.orderOut(nil)
        }
        if speak && store.speakReplies {
            store.mood = .talking
            Voice.shared.speak(text, voice: store.voice)
        }
    }

    private func placeBubble() {
        guard let bubble, let screen = character.screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame, c = character.frame, size = bubble.frame.size
        let x = min(max(c.midX - size.width / 2, area.minX + 4), area.maxX - size.width - 4)
        var y = c.maxY + 4
        if y + size.height > area.maxY { y = c.minY - size.height - 4 }
        bubble.setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: 패널과 메뉴

    private func togglePanel() {
        conversing = false
        if pressedWhileOpen { popover.performClose(nil) } else { showPanel() }
    }

    private func showPanel() {
        guard let view = anchor.contentView else { return }
        bubble.orderOut(nil)
        // 패널은 캐릭터가 아니라 고정된 투명 창에 붙인다. 크기를 바꿔도 패널이 움직이지 않고,
        // 폭을 캐릭터 최대 크기(2배)로 잡아 커진 캐릭터가 패널에 가리지 않는다.
        let c = character.frame, width = characterSize(2.0).width
        anchor.setFrame(NSRect(x: c.midX - width / 2, y: c.minY, width: width, height: c.height), display: false)
        anchor.orderFrontRegardless()
        store.today = Day.today
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minX)
        popover.contentViewController?.view.window?.makeKey()
        if let window = popover.contentViewController?.view.window {
            store.panelOnRight = window.frame.midX > anchor.frame.midX
        }
    }

    func popoverDidClose(_ notification: Notification) {
        panelClosedAt = Date()
        anchor.orderOut(nil)
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        func item(_ title: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        item("음성 명령 (⌥ Space)", #selector(toggleVoice))
        item("할 일 열기", #selector(openToday))
        item("Claude Code 열기", #selector(openClaude))
        menu.addItem(.separator())
        item("캐릭터 보이기/숨기기", #selector(toggleVisible))
        item("위치 초기화", #selector(resetPosition))
        menu.addItem(.separator())
        item("종료", #selector(quit))
        menu.delegate = self
        menuNeedsUpdate(menu)
        return menu
    }

    /// 상태 막대 메뉴는 한 번만 만들기 때문에 열 때마다 설정을 다시 반영한다
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items.first { $0.action == #selector(openClaude) }?.isHidden = !store.developer
    }

    private func makeStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "figure.wave", accessibilityDescription: "Ma Manager")
        statusItem.menu = makeMenu()
    }

    @objc private func openToday() {
        character.orderFrontRegardless()
        store.tab = 0
        showPanel()
    }
    @objc private func openClaude() { ClaudeCode.launch(prompt: "", folder: store.projectFolder) }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func toggleVisible() {
        if character.isVisible {
            popover.performClose(nil)
            bubble.orderOut(nil)
            character.orderOut(nil)
        } else {
            character.orderFrontRegardless()
        }
    }

    /// 액세서리 앱에서도 ⌘C ⌘V ⌘A가 되도록 편집 메뉴를 만든다.
    private func installEditMenu() {
        let main = NSMenu(), holder = NSMenuItem(), edit = NSMenu(title: "편집")
        edit.addItem(withTitle: "실행 취소", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "오려두기", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "복사", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "모두 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        holder.submenu = edit
        main.addItem(holder)
        NSApp.mainMenu = main
    }

    // MARK: 자비스

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.toggleVoice() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x4D614D67), id: 1)
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
    }

    @objc func toggleVoice() {
        if Voice.shared.listening { Voice.shared.stop(); return }
        if store.busy { return }
        conversing = true
        listen(followUp: false)
    }

    private func listen(followUp: Bool) {
        popover.performClose(nil)
        character.orderFrontRegardless()
        Voice.shared.start(
            partial: { [weak self] in self?.say($0, seconds: 30) },
            finish: { [weak self] text in
                guard let self else { return }
                let plain = text.filter { !$0.isWhitespace && !$0.isPunctuation }
                if text.isEmpty {
                    // 이어 말하기에서 아무 말이 없으면 조용히 끝낸다
                    self.conversing = false
                    self.store.mood = .idle
                    if followUp { self.bubble.orderOut(nil) } else { self.say("잘 못 들었어요. 다시 불러 주세요.") }
                } else if ["그만", "그만해", "됐어", "이제됐어", "끝", "대화끝", "그만하자"].contains(plain) {
                    self.conversing = false
                    self.store.mood = .idle
                    self.say("네, 필요하면 또 불러 주세요.", speak: true)
                } else {
                    self.handle(text)
                }
            },
            failure: { [weak self] message in
                self?.conversing = false
                self?.store.mood = .idle
                self?.say(message)
            })
        // 권한이 이미 있으면 start가 바로 듣기 시작한다
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard Voice.shared.listening else { return }
            self?.store.mood = .listening
            self?.say(followUp ? "이어서 말해 주세요…" : "듣고 있어요…", seconds: 30)
        }
    }

    private func handle(_ message: String) {
        guard !store.busy else { return }
        let prompt = Brain.context(for: message, store: store)
        let folder = store.folder
        store.chat.append(ChatLine(fromUser: true, text: message))
        store.busy = true
        store.mood = .thinking
        if !popover.isShown { say("“\(message)”", seconds: 60) }

        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Brain.ask(prompt, folder: folder) }
            DispatchQueue.main.async {
                self.store.busy = false
                self.store.mood = .idle
                let reply: String
                switch result {
                case .success(let answer):
                    reply = Brain.apply(answer.actions, store: self.store) ?? answer.reply
                case .failure(let error):
                    reply = error.localizedDescription
                }
                self.store.chat.append(ChatLine(fromUser: false, text: reply))
                if self.popover.isShown {
                    if self.store.speakReplies {
                        self.store.mood = .talking
                        Voice.shared.speak(reply, voice: self.store.voice)
                    }
                } else {
                    self.say(reply, speak: true)
                }
            }
        }
    }

    // MARK: 알림

    private func checkReminders() {
        let due = store.dueReminders()
        guard !due.isEmpty, !Voice.shared.listening else { return }
        NSSound(named: "Glass")?.play()
        character.orderFrontRegardless()
        say("⏰ " + due.map(\.title).joined(separator: ", ") + " 할 시간이에요!", speak: true, seconds: 60)
    }

    private func greet() {
        let left = store.todayTasks.filter { !$0.done }.count
        store.flash(.happy)
        if left > 0 { say("안녕하세요! 오늘 할 일이 \(left)개 있어요.") }
        checkReminders()
    }
}

// MARK: - 개발용: 화면 캡처와 명령 시험

func snapshot(_ view: some View, size: NSSize, to path: String) {
    let window = NSWindow(contentRect: NSRect(x: -3000, y: -3000, width: size.width, height: size.height),
                          styleMask: .borderless, backing: .buffered, defer: false)
    let host = NSHostingView(rootView: view)
    host.frame = NSRect(origin: .zero, size: size)
    window.contentView = host
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    window.orderOut(nil)
}

let app = NSApplication.shared
let args = CommandLine.arguments
let isTestMode = args.contains("--snapshot") || args.contains("--ask") || args.contains("--code")
if isTestMode && ProcessInfo.processInfo.environment["MAMANAGER_DIR"] == nil {
    print("시험 모드는 실제 데이터를 건드리지 않도록 MAMANAGER_DIR이 필요합니다.")
    exit(1)
}

if args.count > 2 && args[1] == "--ask" {
    let store = Store.shared
    for message in args.dropFirst(2) {
        do {
            let answer = try Brain.ask(Brain.context(for: message, store: store), folder: store.folder)
            // 시험 중에는 앱이나 터미널을 열지 않는다
            Brain.apply(answer.actions.filter { $0.type.hasSuffix("_task") || $0.type == "undo" }, store: store)
            store.chat.append(ChatLine(fromUser: true, text: message))
            store.chat.append(ChatLine(fromUser: false, text: answer.reply))
            print("> \(message)\n  \(answer.reply)\n  actions: \(answer.actions.map(\.type))")
        } catch {
            print("오류: \(error.localizedDescription)")
            exit(1)
        }
    }
    for t in store.tasks { print("  [\(t.done ? "x" : " ")] \(t.day) \(t.time ?? "     ") \(t.title)") }
    exit(0)
}

if args.count > 3 && args[1] == "--code" {
    let runner = CodeRunner.shared
    var printed = 0
    for prompt in args.dropFirst(3) {
        if let problem = runner.run(prompt, folder: args[2]) { print("오류: \(problem)"); exit(1) }
        while runner.running { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
        for line in runner.log.dropFirst(printed) { print("[\(line.kind)] \(line.text)") }
        printed = runner.log.count
    }
    exit(0)
}

if args.count > 2 && args[1] == "--snapshot" {
    app.setActivationPolicy(.accessory)
    let dir = args[2]
    let moods: [Mood] = [.idle, .listening, .thinking, .talking, .dragging, .happy]
    snapshot(HStack(spacing: 0) {
        ForEach(0..<moods.count, id: \.self) { Stickman(mood: moods[$0], t: 5.3).frame(width: 120, height: 170) }
    }.background(Color.gray), size: NSSize(width: 720, height: 170), to: dir + "/moods.png")

    let store = Store.shared
    if store.characterImage != nil, let image = store.characterImage, let shape = store.legShape {
        snapshot(HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { i in
                WalkingImage(image: image, shape: shape, legs: store.legs, t: Double(i) * .pi / 18)
                    .frame(width: 240, height: 340)
            }
        }.background(Color.gray), size: NSSize(width: 960, height: 340), to: dir + "/walk-image.png")
    }
    snapshot(HStack(spacing: 0) {
        ForEach(0..<4, id: \.self) { Stickman(mood: .idle, t: Double($0) * .pi / 18, walk: 1).frame(width: 120, height: 170) }
    }.background(Color.gray), size: NSSize(width: 480, height: 170), to: dir + "/walk-stickman.png")
    store.add("보고서 마무리", day: Day.today, time: "23:59")
    store.add("운동하기", day: Day.today)
    store.add("메일 답장", day: Day.today)
    if let id = store.tasks.last?.id { store.setDone(id, true) }
    store.add("치과", day: Day.string(Date().addingTimeInterval(86400 * 3)), time: "15:00")
    for (tab, name) in ["today", "upcoming", "chat", "code", "settings"].enumerated() {
        store.tab = tab
        snapshot(PanelView().background(Color(NSColor.windowBackgroundColor)),
                 size: NSSize(width: 340, height: 480), to: "\(dir)/panel-\(name).png")
    }
    store.tab = 3
    store.pickingFolder = true
    snapshot(PanelView().background(Color(NSColor.windowBackgroundColor)),
             size: NSSize(width: 340, height: 480), to: dir + "/panel-folder.png")
    snapshot(BubbleView(text: "안녕하세요! 오늘 할 일이 2개 있어요."), size: NSSize(width: 244, height: 50), to: dir + "/bubble.png")
    exit(0)
}

// 두 번 실행해서 졸라맨이 둘이 되지 않게 한다
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
    exit(0)
}
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
