import SwiftUI

/// 그림 캐릭터에서 다리를 나눌 기준. 좌표는 이미지 크기에 대한 비율(위가 0).
struct LegShape {
    var bottom: CGFloat  // 불투명한 부분의 아래 끝
    var height: CGFloat  // 불투명한 부분의 높이
    var middle: CGFloat  // 두 다리를 가르는 가로 위치
    var width: CGFloat = 1  // 불투명한 부분의 너비

    static func measure(_ image: NSImage) -> LegShape {
        let fallback = LegShape(bottom: 1, height: 1, middle: 0.5)
        let side = 160
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return fallback }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()

        func solid(_ x: Int, _ y: Int) -> Bool { (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 }
        let rows = (0..<side).filter { y in (0..<side).contains { solid($0, y) } }
        guard let top = rows.first, let bottom = rows.last, bottom > top else { return fallback }
        // 꼬리처럼 한쪽으로 튀어나온 부분에 덜 흔들리도록 아랫부분의 가운데값을 쓴다
        let band = max(top, bottom - (bottom - top) / 8)
        let xs = (band...bottom).flatMap { y in (0..<side).filter { solid($0, y) } }.sorted()
        return LegShape(bottom: CGFloat(bottom + 1) / CGFloat(side),
                        height: CGFloat(bottom - top + 1) / CGFloat(side),
                        middle: xs.isEmpty ? 0.5 : (CGFloat(xs[xs.count / 2]) + 0.5) / CGFloat(side),
                        width: CGFloat((0..<side).filter { x in rows.contains { solid(x, $0) } }.count) / CGFloat(side))
    }
}

/// 걷는 그림 캐릭터. 그림을 자르지 않고, 다리 쪽을 세로줄로 나눠 발을 번갈아 당겨 올린다.
/// 올리는 정도가 가로로 부드럽게 변해서 꼬리나 그림자가 끊어지지 않는다.
struct WalkingImage: View {
    let image: NSImage
    let shape: LegShape
    let legs: Double  // 캐릭터 높이 중 다리가 차지하는 비율
    let t: Double

    var body: some View {
        let ratio = image.size.width / max(image.size.height, 1)
        let step = sin(t * 9)
        Canvas { context, size in
            let picture = context.resolve(Image(nsImage: image))
            let full = CGRect(origin: .zero, size: size)
            guard legs > 0 else { context.draw(picture, in: full); return }

            let cut = size.height * (shape.bottom - shape.height * legs)
            let legHeight = size.height * shape.height * legs
            var upper = context
            upper.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: cut)))
            upper.draw(picture, in: full)

            let reach = shape.width * 0.22  // 다리 하나가 영향을 주는 너비
            func strip(_ from: CGFloat, _ to: CGFloat, squeeze: CGFloat) {
                guard to > from else { return }
                var lower = context
                lower.translateBy(x: 0, y: cut)
                lower.scaleBy(x: 1, y: squeeze)
                lower.translateBy(x: 0, y: -cut)
                lower.clip(to: Path(CGRect(x: from, y: cut, width: to - from + 0.3, height: legHeight * 2)))
                lower.draw(picture, in: full)
            }
            // 다리 바깥쪽은 그대로, 다리 쪽만 아주 가는 세로줄로 나눠 그린다
            let start = max(0, (shape.middle - reach) * size.width)
            let end = min(size.width, (shape.middle + reach) * size.width)
            strip(0, start, squeeze: 1)
            strip(end, size.width, squeeze: 1)
            let count = max(1, Int((end - start) / 0.6))
            let column = (end - start) / CGFloat(count)
            for i in 0..<count {
                let x = start + CGFloat(i) * column
                let offset = (x + column / 2) / size.width - shape.middle
                // 발 부분은 고르게 올라가고 가장자리에서만 부드럽게 줄어든다
                let edge = min(1, max(0, sin(.pi * abs(offset) / reach) * 1.6))
                let weight = edge * edge * (3 - 2 * edge)
                let phase = offset < 0 ? step : -step
                strip(x, x + column, squeeze: 1 - 0.38 * max(0, phase) * weight)
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .offset(y: -abs(step) * 2)
        .rotationEffect(.degrees(step * 4), anchor: UnitPoint(x: shape.middle, y: shape.bottom))
    }
}
