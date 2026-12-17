import Foundation

/// Quando o MacSenses pode pedir uma estrela no GitHub. Só datas e flags, sem
/// interface, para os testes poderem conferir as regras.
///
/// - Nunca no primeiro dia de uso.
/// - No máximo uma vez por dia ("Agora não" pergunta de novo outro dia).
/// - Nunca mais depois de "Dar estrela no GitHub" ou "Já dei": o app não consegue
///   ver se a pessoa deu a estrela, então acredita na palavra dela.
public struct StarPromptSchedule: Equatable {
    public var firstSeen: Date?
    public var lastShown: Date?
    public var done: Bool

    public init(firstSeen: Date? = nil, lastShown: Date? = nil, done: Bool = false) {
        self.firstSeen = firstSeen
        self.lastShown = lastShown
        self.done = done
    }

    /// Se o pedido pode aparecer em `now`. A primeira chamada só começa a contar
    /// (grava `firstSeen`) e diz que não.
    public mutating func isDue(now: Date, calendar: Calendar = .current) -> Bool {
        if done { return false }
        guard let firstSeen else {
            self.firstSeen = now
            return false
        }
        if calendar.isDate(firstSeen, inSameDayAs: now) { return false }
        if let lastShown, calendar.isDate(lastShown, inSameDayAs: now) { return false }
        return true
    }

    /// O pedido aparece agora.
    public mutating func shown(now: Date) { lastShown = now }

    public enum Answer { case star, notNow, alreadyDid }

    /// O botão que a pessoa apertou.
    public mutating func answered(_ answer: Answer) {
        switch answer {
        case .star, .alreadyDid: done = true
        case .notNow: break   // pergunta de novo outro dia
        }
    }
}
