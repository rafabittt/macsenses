import AppKit
import MacSensesCore

/// Pede uma estrela no GitHub, no máximo 3 vezes ao todo e com 30 dias entre elas. O MacSenses não consegue
/// ver se a pessoa deu a estrela (precisaria do login dela no GitHub), então para de
/// pedir quando ela aperta "Dar estrela no GitHub" ou "Já dei". O primeiro dia de uso
/// fica em paz. As regras estão em `StarPromptSchedule` (núcleo, com testes).
///
/// O pedido só aparece depois que a pessoa usou o menu da barra de menus ou fechou a
/// janela, nunca no meio de uma calibragem.
@MainActor
enum StarPrompt {
    nonisolated static let repository = URL(string: "https://github.com/rafabittt/macsenses")!

    private static let firstSeenKey = "starPrompt.firstSeen"
    private static let lastShownKey = "starPrompt.lastShown"
    private static let timesShownKey = "starPrompt.timesShown"
    private static let doneKey = "starPrompt.done"
    /// `--star-prompt` na linha de comando: mostra na próxima chance, ignorando as regras.
    private static let forced = CommandLine.arguments.contains("--star-prompt")
    private static var shownThisRun = false

    private static var schedule: StarPromptSchedule {
        get {
            let defaults = UserDefaults.standard
            let firstSeen = defaults.object(forKey: firstSeenKey) as? Date
            let lastShown = defaults.object(forKey: lastShownKey) as? Date
            return StarPromptSchedule(firstSeen: firstSeen, lastShown: lastShown,
                                      done: defaults.bool(forKey: doneKey),
                                      timesShown: StarPromptSchedule.timesShown(saved: defaults.object(forKey: timesShownKey) as? Int,
                                                                                firstSeen: firstSeen, lastShown: lastShown))
        }
        set {
            let defaults = UserDefaults.standard
            defaults.set(newValue.firstSeen, forKey: firstSeenKey)
            defaults.set(newValue.lastShown, forKey: lastShownKey)
            defaults.set(newValue.done, forKey: doneKey)
            defaults.set(newValue.timesShown, forKey: timesShownKey)
        }
    }

    /// Começa a contar o primeiro dia de uso. Chamar ao abrir o app.
    static func noteLaunch(now: Date = .now) {
        var s = schedule
        if s.firstSeen == nil {
            s.firstSeen = now
            schedule = s
        }
    }

    private static func isDue() -> Bool {
        var s = schedule
        let due = s.isDue(now: .now)
        schedule = s
        return due
    }

    /// Chamar quando o menu fecha ou a janela fecha. `canShow` é conferido de novo
    /// logo antes de mostrar (por exemplo: sem calibragem em andamento).
    static func showIfDue(canShow: @escaping @MainActor () -> Bool) {
        guard forced ? !shownThisRun : isDue() else { return }
        // Um instante depois, para o item escolhido no menu rodar primeiro.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            MainActor.assumeIsolated {
                guard forced ? !shownThisRun : isDue(), canShow() else { return }
                shownThisRun = true
                show()
            }
        }
    }

    private static func show() {
        var s = schedule
        s.shown(now: .now)
        schedule = s

        let alert = NSAlert()
        alert.messageText = "Está gostando do MacSenses?"
        alert.informativeText = "O MacSenses é gratuito e de código aberto. Uma estrela no GitHub ajuda mais gente a encontrar o app."
        alert.addButton(withTitle: "Dar estrela no GitHub")
        alert.addButton(withTitle: "Agora não")
        alert.addButton(withTitle: "Já dei")

        NSApp.activate(ignoringOtherApps: true)
        let answer: StarPromptSchedule.Answer
        switch alert.runModal() {
        case .alertFirstButtonReturn: answer = .star
        case .alertThirdButtonReturn: answer = .alreadyDid
        default: answer = .notNow
        }
        var after = schedule
        after.answered(answer)
        schedule = after
        if answer == .star { NSWorkspace.shared.open(repository) }
    }
}

/// Quem faz o MacSenses.
enum Developer {
    static let name = "Rafael Bittencourt"
    static let handle = "rafabittt"
    static let profile = URL(string: "https://github.com/rafabittt")!
}
