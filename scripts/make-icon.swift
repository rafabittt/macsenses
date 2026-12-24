// Gera o ícone do MacSenses: um dedo tocando e a onda do toque se espalhando, sobre amarelo.
// Escreve Resources/AppIcon.icns, Resources/icon-1024.png e os ícones do site (docs/assets).
// Uso: swift scripts/make-icon.swift
import AppKit
import CoreGraphics

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

/// Desenha numa grade de 100 × 100 com o zero no canto de cima. Cada tamanho é desenhado de
/// novo (não é uma foto reduzida); nos muito pequenos somem os detalhes que virariam borrão.
func draw(_ px: Int) -> CGImage {
    let s = CGFloat(px), u = s / 100
    let small = px <= 32
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: u, y: -u)

    // Fundo amarelo com sombra curta (a sombra usa pixels, com o eixo y para cima)
    let tile = CGPath(roundedRect: CGRect(x: 9, y: 9, width: 82, height: 82), cornerWidth: 19, cornerHeight: 19, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2 * u), blur: 5 * u, color: rgb(0x000000, 0.3))
    ctx.addPath(tile); ctx.setFillColor(rgb(0xFFC825)); ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(tile); ctx.clip()
    ctx.drawLinearGradient(gradient([(0, rgb(0xFFE985)), (0.5, rgb(0xFFC825)), (1, rgb(0xF5A300))]),
                           start: CGPoint(x: 17, y: 9), end: CGPoint(x: 83, y: 91), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.drawRadialGradient(gradient([(0, rgb(0xFFFFFF, 0.4)), (1, rgb(0xFFFFFF, 0))]),
                           startCenter: CGPoint(x: 34, y: 17), startRadius: 0, endCenter: CGPoint(x: 34, y: 17), endRadius: 66, options: [])

    // A onda do toque
    let tip = CGPoint(x: 43, y: 42)
    let rings: [(CGFloat, CGFloat, CGFloat)] = small ? [(23, 6, 0.95), (34.5, 5, 0.5)] : [(22, 4, 0.95), (31, 3.4, 0.6), (40, 2.8, 0.32)]
    for (radius, width, alpha) in rings {
        ctx.setStrokeColor(rgb(0x3A2900, alpha)); ctx.setLineWidth(width)
        ctx.strokeEllipse(in: CGRect(x: tip.x - radius, y: tip.y - radius, width: radius * 2, height: radius * 2))
    }

    // O dedo, inclinado, entrando pelo canto de baixo
    ctx.translateBy(x: tip.x, y: tip.y); ctx.rotate(by: -38 * .pi / 180); ctx.translateBy(x: -tip.x, y: -tip.y)
    let finger = CGMutablePath()
    finger.move(to: CGPoint(x: 27, y: 48))
    finger.addArc(center: CGPoint(x: 43, y: 48), radius: 16, startAngle: .pi, endAngle: 0, clockwise: false)
    finger.addQuadCurve(to: CGPoint(x: 60.5, y: 65), control: CGPoint(x: 59, y: 57))
    finger.addLine(to: CGPoint(x: 60.5, y: 120)); finger.addLine(to: CGPoint(x: 25.5, y: 120)); finger.addLine(to: CGPoint(x: 25.5, y: 65))
    finger.addQuadCurve(to: CGPoint(x: 27, y: 48), control: CGPoint(x: 27, y: 57))
    finger.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -1.8 * u), blur: 4.5 * u, color: rgb(0x6B4300, 0.45))
    ctx.addPath(finger); ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(finger); ctx.clip()
    ctx.drawLinearGradient(gradient([(0, rgb(0xFFFFFF)), (1, rgb(0xEFE7D2))]), start: CGPoint(x: 43, y: 32), end: CGPoint(x: 43, y: 112), options: [.drawsAfterEndLocation])
    ctx.restoreGState()

    // A unha
    let nail = CGMutablePath()
    nail.move(to: CGPoint(x: 33.5, y: 48)); nail.addLine(to: CGPoint(x: 33.5, y: 45))
    nail.addArc(center: CGPoint(x: 43, y: 45), radius: 9.5, startAngle: .pi, endAngle: 0, clockwise: false)
    nail.addLine(to: CGPoint(x: 52.5, y: 48))
    nail.addQuadCurve(to: CGPoint(x: 47.5, y: 53), control: CGPoint(x: 52.5, y: 53))
    nail.addLine(to: CGPoint(x: 38.5, y: 53))
    nail.addQuadCurve(to: CGPoint(x: 33.5, y: 48), control: CGPoint(x: 33.5, y: 53))
    nail.closeSubpath()
    ctx.addPath(nail); ctx.setFillColor(rgb(small ? 0xF7B500 : 0xFFCB2E)); ctx.fillPath()

    // A dobra do dedo
    if !small {
        ctx.move(to: CGPoint(x: 36, y: 66)); ctx.addQuadCurve(to: CGPoint(x: 50, y: 66), control: CGPoint(x: 43, y: 69.5))
        ctx.setStrokeColor(rgb(0xD9C48E)); ctx.setLineWidth(2); ctx.setLineCap(.round); ctx.strokePath()
    }
    return ctx.makeImage()!
}

func png(_ px: Int, to path: String) {
    try! NSBitmapImageRep(cgImage: draw(px)).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent().path
let set = root + "/Resources/AppIcon.iconset"
try? FileManager.default.removeItem(atPath: set)
try! FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    png(base, to: "\(set)/icon_\(base)x\(base).png")
    png(base * 2, to: "\(set)/icon_\(base)x\(base)@2x.png")
}
let pack = Process()
pack.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
pack.arguments = ["-c", "icns", set, "-o", root + "/Resources/AppIcon.icns"]
try! pack.run()
pack.waitUntilExit()
guard pack.terminationStatus == 0 else { fatalError("iconutil falhou") }
try! FileManager.default.removeItem(atPath: set)
png(1024, to: root + "/Resources/icon-1024.png")
png(64, to: root + "/docs/assets/favicon.png")
for px in [180, 256, 512] { png(px, to: "\(root)/docs/assets/icon-\(px).png") }
