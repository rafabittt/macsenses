import Foundation

/// Quando o MacSenses pode pedir uma estrela no GitHub. Só datas e flags, sem
/// interface, para os testes poderem conferir as regras.
///
/// - Nunca no primeiro dia de uso.
/// - "Agora não" pergunta de novo depois de 30 dias, no máximo 3 vezes ao todo.
/// - Nunca mais depois de "Dar estrela no GitHub" ou "Já dei": o app não consegue
///   ver se a pessoa deu a estrela, então acredita na palavra dela.
public struct StarPromptSchedule: Equatable {
    public var firstSeen: Date?
    public var lastShown: Date?
    public var done: Bool
    /// Quantas vezes o pedido já apareceu.
    public var timesShown: Int

    public static let daysBetween = 30
    public static let mostTimes = 3

    public init(firstSeen: Date? = nil, lastShown: Date? = nil, done: Bool = false, timesShown: Int = 0) {
        self.firstSeen = firstSeen
        self.lastShown = lastShown
        self.done = done
        self.timesShown = timesShown
    }

    /// Se o pedido pode aparecer em `now`. A primeira chamada só começa a contar
    /// (grava `firstSeen`) e diz que não.
    public mutating func isDue(now: Date, calendar: Calendar = .current) -> Bool {
        if done || timesShown >= Self.mostTimes { return false }
        guard let firstSeen else {
            self.firstSeen = now
            return false
        }
        if calendar.isDate(firstSeen, inSameDayAs: now) { return false }
        guard let lastShown else { return true }
        guard let next = calendar.date(byAdding: .day, value: Self.daysBetween, to: lastShown) else { return false }
        return now >= next
    }

    /// O pedido aparece agora.
    public mutating func shown(now: Date) {
        lastShown = now
        timesShown += 1
    }

    /// As versões antigas perguntavam uma vez por dia e não contavam. Sem a contagem
    /// guardada, vale o máximo que elas podem ter perguntado: uma vez por dia depois do primeiro.
    public static func timesShown(saved: Int?, firstSeen: Date?, lastShown: Date?,
                                  calendar: Calendar = .current) -> Int {
        if let saved { return saved }
        guard let lastShown else { return 0 }
        guard let firstSeen else { return 1 }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: firstSeen),
                                           to: calendar.startOfDay(for: lastShown)).day ?? 1
        return max(1, days)
    }

    public enum Answer { case star, notNow, alreadyDid }

    /// O botão que a pessoa apertou.
    public mutating func answered(_ answer: Answer) {
        switch answer {
        case .star, .alreadyDid: done = true
        case .notNow: break   // pergunta de novo em 30 dias
        }
    }
}
