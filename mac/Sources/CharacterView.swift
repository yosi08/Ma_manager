import SwiftUI
import UniformTypeIdentifiers

struct CharacterView: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var code = CodeRunner.shared

    /// 코딩 작업 중에는 가만히 있을 때 생각하는 자세를 한다
    private var mood: Mood { code.running && store.mood == .idle ? .thinking : store.mood }

    private var walking: Bool { store.walking && store.mood == .idle }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                if let image = store.characterImage, walking, !store.isAnimated, let shape = store.legShape {
                    WalkingImage(image: image, shape: shape, legs: store.legs, t: t)
                        .padding(8)
                } else if let image = store.characterImage {
                    AnimatedImage(image: image)
                        .padding(8)
                        .rotationEffect(.degrees(tilt(t)), anchor: mood == .dragging ? .top : .bottom)
                        .offset(y: bounce(t))
                } else {
                    Stickman(mood: mood, t: t, walk: walking ? store.facing : nil)
                }
                badge(t)
            }
        }
    }

    private func tilt(_ t: Double) -> Double {
        switch mood {
        case .dragging: return sin(t * 9) * 10
        case .listening: return 6
        case .talking: return sin(t * 10) * 3
        case .thinking: return sin(t * 3) * 5
        default: return 0
        }
    }

    private func bounce(_ t: Double) -> Double {
        if walking { return -abs(sin(t * 9)) * 3 }  // GIF는 통통 튀며 걷는다
        return mood == .happy ? -abs(sin(t * 8)) * 8 : 0
    }

    @ViewBuilder private func badge(_ t: Double) -> some View {
        let symbol: String? = switch mood {
        case .listening: "🎙️"
        case .thinking: ["·", "··", "···"][Int(t * 3) % 3]
        default: nil
        }
        if let symbol {
            Text(symbol)
                .font(.system(size: 20, weight: .bold))
                .padding(.horizontal, 6)
                .background(Capsule().fill(Color.white))
                .foregroundColor(.black)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
    }
}

struct Stickman: View {
    let mood: Mood
    let t: Double
    var walk: Double? = nil  // 걷는 방향

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / 120, size.height / 170)
            ctx.translateBy(x: (size.width - 120 * s) / 2, y: (size.height - 170 * s) / 2)
            ctx.scaleBy(x: s, y: s)

            let breathe = 0.0
            let jump = mood == .happy ? -abs(sin(t * 8)) * 10 : 0
            let swing = mood == .dragging ? sin(t * 9) * 9 : 0

            let head = CGPoint(x: 60 + (mood == .listening ? 4 : 0), y: 32 + breathe + jump)
            let neck = CGPoint(x: 60, y: 52 + breathe + jump)
            let hip = CGPoint(x: 60, y: 104 + jump)

            var leftHand = CGPoint(x: 33, y: 96 + breathe + jump)
            var rightHand = CGPoint(x: 87, y: 96 + breathe + jump)
            var leftElbow = CGPoint(x: 42, y: 72 + breathe + jump)
            var rightElbow = CGPoint(x: 78, y: 72 + breathe + jump)

            switch mood {
            case .idle:
                break
            case .listening:
                rightElbow = CGPoint(x: 90, y: 58)
                rightHand = CGPoint(x: 80, y: 34)
            case .thinking:
                rightElbow = CGPoint(x: 80, y: 76)
                rightHand = CGPoint(x: 66, y: 50 + sin(t * 6) * 2)
            case .talking:
                leftHand = CGPoint(x: 26, y: 66 + sin(t * 8) * 8)
                rightHand = CGPoint(x: 94, y: 66 - sin(t * 8) * 8)
            case .dragging:
                leftElbow = CGPoint(x: 30, y: 58)
                rightElbow = CGPoint(x: 90, y: 58)
                leftHand = CGPoint(x: 22, y: 24)
                rightHand = CGPoint(x: 98, y: 24)
            case .happy:
                leftHand = CGPoint(x: 24, y: 30 + jump)
                rightHand = CGPoint(x: 96, y: 30 + jump)
                leftElbow = CGPoint(x: 36, y: 60 + jump)
                rightElbow = CGPoint(x: 84, y: 60 + jump)
            }

            let step = sin(t * 9)
            if walk != nil {
                // 팔은 다리와 반대로 흔든다
                leftElbow = CGPoint(x: 46 - 4 * step, y: 76)
                leftHand = CGPoint(x: 36 - 10 * step, y: 92)
                rightElbow = CGPoint(x: 74 + 4 * step, y: 76)
                rightHand = CGPoint(x: 84 + 10 * step, y: 92)
            }

            var body = Path()
            body.addEllipse(in: CGRect(x: head.x - 20, y: head.y - 20, width: 40, height: 40))
            body.move(to: neck)
            body.addLine(to: hip)
            let shoulder = CGPoint(x: neck.x, y: neck.y + 8)
            for (elbow, hand) in [(leftElbow, leftHand), (rightElbow, rightHand)] {
                body.move(to: shoulder)
                body.addLine(to: elbow)
                body.addLine(to: hand)
            }
            for side in [-1.0, 1.0] {
                if let walk {
                    let swingLeg = step * side
                    let lift = max(0, cos(t * 9) * side) * 12
                    body.move(to: hip)
                    body.addLine(to: CGPoint(x: 60 + side * 5 + swingLeg * 14 + walk * lift * 0.6, y: 132 - lift * 0.5))
                    body.addLine(to: CGPoint(x: 60 + side * 8 + swingLeg * 24, y: 160 - lift))
                    continue
                }
                body.move(to: hip)
                body.addLine(to: CGPoint(x: 60 + side * 14 + swing, y: 132 + jump))
                body.addLine(to: CGPoint(x: 60 + side * 22 + swing * 1.8, y: 160 + jump))
            }

            // 어두운 배경에서도 보이도록 흰 테두리를 먼저 그린다
            ctx.stroke(body, with: .color(.white), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: head.x - 20, y: head.y - 20, width: 40, height: 40)), with: .color(.white))
            ctx.stroke(body, with: .color(.black), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))

            let blink = t.truncatingRemainder(dividingBy: 4) < 0.15
            for dx in [-7.0, 7.0] {
                let eye = CGRect(x: head.x + dx - 2.5, y: head.y - (blink ? 3 : 6), width: 5, height: blink ? 1.5 : 6)
                ctx.fill(Path(ellipseIn: eye), with: .color(.black))
            }
            var mouth = Path()
            if mood == .talking || mood == .dragging {
                let open = mood == .dragging ? 8 : 3 + abs(sin(t * 14)) * 6
                mouth.addEllipse(in: CGRect(x: head.x - 4, y: head.y + 5, width: 8, height: open))
                ctx.fill(mouth, with: .color(.black))
            } else {
                mouth.move(to: CGPoint(x: head.x - 7, y: head.y + 7))
                mouth.addQuadCurve(to: CGPoint(x: head.x + 7, y: head.y + 7), control: CGPoint(x: head.x, y: head.y + 14))
                ctx.stroke(mouth, with: .color(.black), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
        }
    }
}

/// GIF도 움직이도록 NSImageView를 쓴다.
struct AnimatedImage: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.animates = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        if view.image !== image { view.image = image }
    }
}

/// 캐릭터 위에 덮어서 클릭, 드래그, 우클릭, 이미지 끌어다 놓기를 처리한다.
final class CharacterHostView: NSView {
    var onPress: (() -> Void)?
    var onClick: (() -> Void)?
    var onMoved: (() -> Void)?
    var menuProvider: (() -> NSMenu)?
    private var start = NSPoint.zero
    private var origin = NSPoint.zero
    private var dragged = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onPress?()
        start = NSEvent.mouseLocation
        origin = window?.frame.origin ?? .zero
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        let dx = now.x - start.x, dy = now.y - start.y
        if !dragged && hypot(dx, dy) < 4 { return }
        dragged = true
        Store.shared.mood = .dragging
        window?.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
        onMoved?()
    }

    override func mouseUp(with event: NSEvent) {
        if dragged {
            Store.shared.mood = .idle
            onMoved?()
        } else {
            onClick?()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() }

    private func imageURL(_ info: NSDraggingInfo) -> URL? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingContentsConformToTypes: [UTType.image.identifier]]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)?.first as? URL
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        imageURL(sender) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = imageURL(sender) else { return false }
        return Store.shared.setCharacter(from: url)
    }
}
