// DMG 창 배경을 그린다. 사용: swiftc make-background.swift -o /tmp/mkbg && /tmp/mkbg scripts/dmg
// (결과: background.png, 480x580 1x)
import AppKit

// DMG 창 배경. 위에 앱, 아래에 Applications, 사이에 화살표와 안내 문구.
// 창 크기(포인트): 480 x 580. 아이콘 중심: 앱 (240, 170), Applications (240, 430).
let width: CGFloat = 480
let height: CGFloat = 580

func render(scale: CGFloat, to path: String) {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    // 위쪽 기준 좌표로 그린다. flipped 컨텍스트여야 글자가 뒤집히지 않는다.
    let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    cg.scaleBy(x: scale, y: scale)
    cg.translateBy(x: 0, y: height)
    cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)

    // 배경: 아이콘과 같은 밝은 회색에서 아주 옅은 민트로.
    let gradient = NSGradient(colors: [
        NSColor(red: 0.953, green: 0.953, blue: 0.969, alpha: 1),
        NSColor(red: 0.906, green: 0.965, blue: 0.945, alpha: 1),
    ])!
    gradient.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

    // 안내 문구
    func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
            .paragraphStyle: paragraph,
        ]
        NSAttributedString(string: string, attributes: attributes)
            .draw(in: NSRect(x: 0, y: y, width: width, height: size * 1.5))
    }
    text("Darak 설치", size: 20, weight: .semibold, color: NSColor(white: 0.15, alpha: 1), y: 30)
    text("아래 Applications 폴더로 끌어다 놓으세요", size: 13, weight: .regular, color: NSColor(white: 0.4, alpha: 1), y: 62)

    // 화살표: 앱 아이콘 아래(라벨 포함)에서 Applications 위까지, 아이콘의 초록색.
    let green = NSColor(red: 0.247, green: 0.749, blue: 0.604, alpha: 1)
    green.setStroke()
    let shaft = NSBezierPath()
    shaft.move(to: NSPoint(x: 240, y: 290))
    shaft.line(to: NSPoint(x: 240, y: 346))
    shaft.lineWidth = 6
    shaft.lineCapStyle = .round
    shaft.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: 222, y: 330))
    head.line(to: NSPoint(x: 240, y: 350))
    head.line(to: NSPoint(x: 258, y: 330))
    head.lineWidth = 6
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()

    text("Drag Darak to Applications", size: 11, weight: .regular, color: NSColor(white: 0.55, alpha: 1), y: 548)

    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let out = CommandLine.arguments[1]
render(scale: 1, to: out + "/background.png")
