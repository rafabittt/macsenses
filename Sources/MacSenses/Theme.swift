import AppKit
import MacSensesCore
import SwiftUI

/// Visual do MacSenses: bancada de medição. Neutros grafite (o app fica horas na tela, então as superfícies
/// ficam quietas) e uma cor só, o amarelo de instrumento de medição, usada onde há sinal: o traço da
/// vibração, o que está ativo, o que acabou de acontecer. Amarelo é a cor própria do MacSenses.
/// Não segue o Grafite de propósito.
extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Theme {
    // Neutros grafite
    static let bg = Color(light: 0xEEEEEC, dark: 0x131314)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let raised = Color(light: 0xF7F7F6, dark: 0x242426)
    /// Rebaixado: teclas, trackpad, trilhos.
    static let well = Color(light: 0xE6E6E3, dark: 0x0F0F10)
    static let ink = Color(light: 0x1B1B1D, dark: 0xF1F1F2)
    static let secondary = Color(light: 0x5C5C61, dark: 0xA2A2A7)
    static let muted = Color(light: 0x66666B, dark: 0x8E8E93)
    static let hairline = Color(light: 0xDCDCD9, dark: 0x2E2E31)

    // A cor viva: amarelo de instrumento
    static let accent = Color(light: 0xFFC414, dark: 0xFFCB2E)
    /// Texto e traços na cor, com contraste sobre as superfícies (6:1 no claro).
    static let accentInk = Color(light: 0x7F5C00, dark: 0xFFD54F)
    static let onAccent = Color(hex: 0x1E1700)
    static let good = Color(light: 0x28784A, dark: 0x5BC48A)
    static let bad = Color(light: 0xC2412E, dark: 0xF07A66)

    // A tela do Mac no desenho é sempre escura, como uma tela de verdade.
    static let glass = Color(hex: 0x161618)
    static let glassCell = Color(hex: 0x232326)
    static let glassLine = Color(hex: 0x34343A)
    static let glassInk = Color(hex: 0xEDEDEE)
    static let glassMuted = Color(hex: 0x8A8A90)
    static let glassAccent = Color(hex: 0xFFCB2E)

    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
    /// Só para medidas (g, graus, °/s) e diagnóstico.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static let cardRadius: CGFloat = 16
    static let controlRadius: CGFloat = 8
}

/// Cartão quieto: superfície, borda fina e sombra curta e neutra.
struct Card: ViewModifier {
    var radius: CGFloat = Theme.cardRadius
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }
}

extension View {
    func card(radius: CGFloat = Theme.cardRadius) -> some View { modifier(Card(radius: radius)) }
}

struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(13, .medium))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Theme.accent))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(13, .medium))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                .fill(configuration.isPressed ? Theme.raised : Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).strokeBorder(Theme.hairline))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Marca do MacSenses: um pulso de vibração amarelo sobre grafite (o mesmo desenho do ícone).
struct BrandMark: View {
    var size: CGFloat = 28
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(Color(hex: 0x1C1C1E))
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1)
            PulseShape()
                .stroke(Color(hex: 0xFFCB2E), style: StrokeStyle(lineWidth: max(1.6, size * 0.075), lineCap: .round, lineJoin: .round))
                .padding(size * 0.2)
        }
        .frame(width: size, height: size)
    }
}

/// Traço de sismógrafo: linha calma, um pico, linha calma.
struct PulseShape: Shape {
    func path(in r: CGRect) -> Path {
        let pts: [(CGFloat, CGFloat)] = [(0, 0.5), (0.28, 0.5), (0.38, 0.30), (0.48, 0.95), (0.58, 0.05), (0.68, 0.62), (0.76, 0.5), (1, 0.5)]
        var p = Path()
        for (i, q) in pts.enumerated() {
            let pt = CGPoint(x: r.minX + q.0 * r.width, y: r.minY + q.1 * r.height)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

/// "tap", "tap tap", "tap tap tap".
func tapWords(_ count: Int) -> String {
    Array(repeating: "tap", count: max(1, count)).joined(separator: " ")
}

func sideName(_ side: Side) -> String { side == .left ? "Esquerda" : "Direita" }

/// "força 0,31 g".
func force(_ g: Double, digits: Int = 2) -> String { "força " + reading(g, digits: digits, signed: false) + " g" }

/// Número com vírgula decimal e sinal fixo (para leituras ao vivo que não podem "pular").
func reading(_ v: Double, digits: Int = 2, signed: Bool = true) -> String {
    let s = String(format: "%\(signed ? "+" : "").\(digits)f", v).replacingOccurrences(of: ".", with: ",")
    return s.replacingOccurrences(of: "-", with: "−")
}
