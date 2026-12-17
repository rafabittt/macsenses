// Gera Resources/AppIcon.icns: grafite com um pulso de vibração amarelo (o traço de sismógrafo do app).
// Uso: swift scripts/make-icon.swift
import AppKit
import CoreGraphics

func draw(_ s: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: s, height: s))
    img.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext
    let rect = CGRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let squircle = CGPath(roundedRect: rect, cornerWidth: s * 0.18, cornerHeight: s * 0.18, transform: nil)
    // Sombra curta e neutra
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    ctx.addPath(squircle); ctx.setFillColor(NSColor(hex: 0x1C1C1E).cgColor); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(squircle); ctx.clip()
    // Leve mudança de tom dentro do mesmo grafite (sem trocar de cor)
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [NSColor(hex: 0x2A2A2D).cgColor, NSColor(hex: 0x18181A).cgColor] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s * 0.9), end: CGPoint(x: 0, y: s * 0.1), options: [])
    // Linha de base fraca (a escala do instrumento)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.08).cgColor)
    ctx.setLineWidth(s * 0.006)
    for y in [0.32, 0.68] {
        ctx.move(to: CGPoint(x: s * 0.18, y: s * y)); ctx.addLine(to: CGPoint(x: s * 0.82, y: s * y))
    }
    ctx.strokePath()
    // O pulso
    let pts: [(CGFloat, CGFloat)] = [(0.0, 0.5), (0.28, 0.5), (0.38, 0.70), (0.48, 0.05), (0.58, 0.95), (0.68, 0.38), (0.76, 0.5), (1.0, 0.5)]
    let box = CGRect(x: s * 0.2, y: s * 0.24, width: s * 0.6, height: s * 0.52)
    let path = CGMutablePath()
    for (i, p) in pts.enumerated() {
        let pt = CGPoint(x: box.minX + p.0 * box.width, y: box.minY + p.1 * box.height)
        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
    }
    ctx.addPath(path)
    ctx.setStrokeColor(NSColor(hex: 0xFFCB2E).cgColor)
    ctx.setLineWidth(s * 0.05); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()
    // Borda fina para separar do fundo escuro
    ctx.addPath(squircle)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.10).cgColor)
    ctx.setLineWidth(s * 0.004)
    ctx.strokePath()
    img.unlockFocus()
    return img
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

func png(_ img: NSImage, _ px: Int, to path: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent().path
let set = root + "/Resources/AppIcon.iconset"
try? FileManager.default.removeItem(atPath: set)
try! FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
let big = draw(1024)
png(big, 1024, to: root + "/Resources/icon-1024.png")
for (base, retina, px) in [(16, false, 16), (16, true, 32), (32, false, 32), (32, true, 64), (128, false, 128), (128, true, 256),
                           (256, false, 256), (256, true, 512), (512, false, 512), (512, true, 1024)] {
    png(big, px, to: "\(set)/icon_\(base)x\(base)\(retina ? "@2x" : "").png")
}
