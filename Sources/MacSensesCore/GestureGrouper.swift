import Foundation

/// "tap" (1), "tap tap" (2) ou "tap tap tap" (3) de um lado.
public struct Gesture: Equatable {
    public var side: Side
    public var count: Int
    public init(side: Side, count: Int) { self.side = side; self.count = count }
}

/// Junta batidas seguidas do mesmo lado em um gesto.
///
/// Para não atrasar à toa: se não existe ação configurada para mais batidas naquele lado,
/// o gesto dispara na hora; só espera a janela quando uma batida a mais ainda pode vir.
public final class GestureGrouper {
    public var window = 0.38
    public var maxCount = 3
    /// Diz se há ação para (lado, nº de batidas). Padrão: tudo configurado (sempre espera a janela).
    public var hasAction: (Side, Int) -> Bool = { _, _ in true }

    private var pending: (side: Side, count: Int, last: Double)?

    public init() {}

    /// Instante em que o gesto pendente deve disparar se nada mais acontecer.
    public var deadline: Double? { pending.map { $0.last + window } }

    public func tap(_ side: Side, at t: Double) -> [Gesture] {
        var out: [Gesture] = []
        if let p = pending, p.side != side || t - p.last > window {
            out.append(Gesture(side: p.side, count: p.count))
            pending = nil
        }
        let count = min((pending?.count ?? 0) + 1, maxCount)
        let higherExists = count < maxCount && ((count + 1)...maxCount).contains { hasAction(side, $0) }
        if count >= maxCount || !higherExists {
            pending = nil
            out.append(Gesture(side: side, count: count))
        } else {
            pending = (side, count, t)
        }
        return out
    }

    public func poll(at t: Double) -> Gesture? {
        guard let p = pending, t - p.last > window else { return nil }
        pending = nil
        return Gesture(side: p.side, count: p.count)
    }

    public func reset() { pending = nil }
}
