import Foundation

/// As quatro bordas do trackpad. Nas laterais o dedo desliza para cima e para baixo;
/// nas bordas de cima e de baixo, para os lados.
public enum TrackpadEdge: String, Codable, CaseIterable {
    case left, right, top, bottom
    public var isVertical: Bool { self == .left || self == .right }
}

/// Um dedo no trackpad, em coordenadas de 0 a 1 (x da esquerda para a direita, y de baixo para cima).
public struct TouchPoint: Equatable {
    public var id: Int
    public var x: Double
    public var y: Double
    public init(id: Int, x: Double, y: Double) { self.id = id; self.x = x; self.y = y }
}

public enum EdgeEvent: Equatable {
    case began(TrackpadEdge)
    /// +1 = para cima (laterais) ou para a direita (cima/baixo); -1 = o contrário.
    case step(TrackpadEdge, Int)
    case ended(TrackpadEdge)
}

/// Transforma um dedo deslizando rente a uma borda do trackpad em passos (+1/-1).
///
/// Para não atrapalhar o uso normal: só vale com **um dedo**, que **começou** dentro da faixa da borda e
/// andou **ao longo** dela antes de andar para dentro. Tocar, clicar ou mover o cursor saindo da borda
/// continua normal.
public final class EdgeSlider {
    /// Largura da faixa de cada borda (fração do trackpad).
    public var band = 0.09
    /// Quanto o dedo precisa andar ao longo da borda para começar (fração do trackpad).
    public var engageDistance = 0.025
    /// Se o dedo andar isso para dentro antes de começar, é uso normal do trackpad.
    public var cancelDistance = 0.06
    public var isEnabled: (TrackpadEdge) -> Bool = { _ in true }
    /// Distância (fração do trackpad) que vale um passo, por borda.
    public var stepSize: (TrackpadEdge) -> Double = { _ in 0.06 }

    public private(set) var active: TrackpadEdge?

    private enum Candidate {
        case none
        case outside(id: Int)                                  // dedo que começou fora: ignora até soltar
        case edge(id: Int, edge: TrackpadEdge, startX: Double, startY: Double)
    }
    private var candidate = Candidate.none
    private var lastAlong = 0.0
    private var accumulated = 0.0

    public init() {}

    /// Borda cuja faixa contém o ponto (a mais próxima, nos cantos).
    public func edge(at x: Double, _ y: Double) -> TrackpadEdge? {
        let d: [(TrackpadEdge, Double)] = [(.left, x), (.right, 1 - x), (.bottom, y), (.top, 1 - y)]
        guard let nearest = d.min(by: { $0.1 < $1.1 }), nearest.1 <= band else { return nil }
        return nearest.0
    }

    private static func along(_ e: TrackpadEdge, _ p: TouchPoint) -> Double { e.isVertical ? p.y : p.x }
    private static func across(_ e: TrackpadEdge, _ p: TouchPoint) -> Double { e.isVertical ? p.x : p.y }

    /// Recebe os dedos do quadro atual e devolve o que aconteceu.
    public func update(_ touches: [TouchPoint]) -> [EdgeEvent] {
        guard touches.count == 1, let t = touches.first else { return reset() }
        var out: [EdgeEvent] = []

        // Já deslizando: conta passos.
        if let e = active, case .edge(let id, _, _, _) = candidate, id == t.id {
            let a = Self.along(e, t)
            accumulated += a - lastAlong
            lastAlong = a
            let step = max(stepSize(e), 0.005)
            while accumulated >= step { out.append(.step(e, 1)); accumulated -= step }
            while accumulated <= -step { out.append(.step(e, -1)); accumulated += step }
            return out
        }
        if active != nil { out += reset() }   // outro dedo assumiu: termina o anterior

        switch candidate {
        case .outside(let id) where id == t.id:
            return out
        case .edge(let id, let e, let sx, let sy) where id == t.id:
            let start = TouchPoint(id: id, x: sx, y: sy)
            let dAlong = Self.along(e, t) - Self.along(e, start)
            let dAcross = abs(Self.across(e, t) - Self.across(e, start))
            if dAcross > cancelDistance {
                candidate = .outside(id: id)
            } else if abs(dAlong) >= engageDistance, abs(dAlong) >= 2 * dAcross {
                active = e
                lastAlong = Self.along(e, t)
                accumulated = 0
                out.append(.began(e))
            }
            return out
        default:
            // Dedo novo: só vira candidato se começou numa borda ligada.
            if let e = edge(at: t.x, t.y), isEnabled(e) {
                candidate = .edge(id: t.id, edge: e, startX: t.x, startY: t.y)
            } else {
                candidate = .outside(id: t.id)
            }
            return out
        }
    }

    /// Dedo solto (ou mais de um dedo): termina o que estiver ativo.
    @discardableResult
    public func reset() -> [EdgeEvent] {
        candidate = .none
        accumulated = 0
        guard let e = active else { return [] }
        active = nil
        return [.ended(e)]
    }
}
