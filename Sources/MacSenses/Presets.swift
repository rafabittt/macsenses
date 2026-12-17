import AppKit
import ApplicationServices
import MacSensesCore

struct Preset: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let action: Action
    init(_ title: String, _ symbol: String, _ action: Action) {
        self.id = title; self.title = title; self.symbol = symbol; self.action = action
    }
}

struct PresetGroup: Identifiable {
    let title: String
    let items: [Preset]
    var id: String { title }
}

enum Mod {
    static let cmd: UInt64 = 0x100000
    static let shift: UInt64 = 0x20000
    static let opt: UInt64 = 0x80000
    static let ctrl: UInt64 = 0x40000
    static let fn: UInt64 = 0x800000
}

enum Presets {
    private static func keys(_ code: UInt16, _ flags: UInt64, _ label: String) -> Action {
        .keys(code: code, flags: flags, label: label)
    }

    static let groups: [PresetGroup] = [
        PresetGroup(title: "Janelas e espaços", items: [
            Preset("Mission Control", "rectangle.3.group", keys(126, Mod.ctrl, "Mission Control")),
            Preset("Janelas do app (Exposé)", "square.stack", keys(125, Mod.ctrl, "Janelas do app")),
            Preset("Espaço à esquerda", "arrow.left.square", keys(123, Mod.ctrl, "Espaço à esquerda")),
            Preset("Espaço à direita", "arrow.right.square", keys(124, Mod.ctrl, "Espaço à direita")),
            Preset("Alternar app (⌘⇥)", "square.on.square", keys(48, Mod.cmd, "Alternar app")),
            Preset("Minimizar janela", "minus.rectangle", keys(46, Mod.cmd, "Minimizar janela")),
            Preset("Esconder app", "eye.slash", keys(4, Mod.cmd, "Esconder app")),
            Preset("Tela cheia", "arrow.up.left.and.arrow.down.right", keys(3, Mod.cmd | Mod.ctrl, "Tela cheia")),
        ]),
        PresetGroup(title: "Música e som", items: [
            Preset("Tocar / pausar", "playpause", .media(.playPause, label: "Tocar / pausar")),
            Preset("Próxima faixa", "forward.end", .media(.next, label: "Próxima faixa")),
            Preset("Faixa anterior", "backward.end", .media(.previous, label: "Faixa anterior")),
            Preset("Volume +", "speaker.plus", .media(.volumeUp, label: "Volume +")),
            Preset("Volume −", "speaker.minus", .media(.volumeDown, label: "Volume −")),
            Preset("Silenciar", "speaker.slash", .media(.mute, label: "Silenciar")),
            Preset("Brilho +", "sun.max", .media(.brightnessUp, label: "Brilho +")),
            Preset("Brilho −", "sun.min", .media(.brightnessDown, label: "Brilho −")),
        ]),
        PresetGroup(title: "Sistema", items: [
            Preset("Spotlight", "magnifyingglass", keys(49, Mod.cmd, "Spotlight")),
            Preset("Captura de área", "viewfinder", keys(21, Mod.cmd | Mod.shift, "Captura de área")),
            Preset("Captura da tela toda", "camera.viewfinder", keys(20, Mod.cmd | Mod.shift, "Captura da tela")),
            Preset("Barra de capturas", "record.circle", keys(23, Mod.cmd | Mod.shift, "Barra de capturas")),
            Preset("Emojis", "face.smiling", keys(49, Mod.cmd | Mod.ctrl, "Emojis")),
            Preset("Bloquear tela", "lock", keys(12, Mod.cmd | Mod.ctrl, "Bloquear tela")),
        ]),
        PresetGroup(title: "Navegador", items: [
            Preset("Nova aba", "plus.square", keys(17, Mod.cmd, "Nova aba")),
            Preset("Fechar aba", "xmark.square", keys(13, Mod.cmd, "Fechar aba")),
            Preset("Reabrir aba fechada", "arrow.uturn.backward.square", keys(17, Mod.cmd | Mod.shift, "Reabrir aba")),
            Preset("Aba seguinte", "chevron.right.square", keys(30, Mod.cmd | Mod.shift, "Aba seguinte")),
            Preset("Aba anterior", "chevron.left.square", keys(33, Mod.cmd | Mod.shift, "Aba anterior")),
            Preset("Voltar página", "chevron.backward", keys(33, Mod.cmd, "Voltar página")),
            Preset("Recarregar", "arrow.clockwise", keys(15, Mod.cmd, "Recarregar")),
        ]),
        PresetGroup(title: "Edição", items: [
            Preset("Copiar", "doc.on.doc", keys(8, Mod.cmd, "Copiar")),
            Preset("Colar", "doc.on.clipboard", keys(9, Mod.cmd, "Colar")),
            Preset("Desfazer", "arrow.uturn.backward", keys(6, Mod.cmd, "Desfazer")),
            Preset("Refazer", "arrow.uturn.forward", keys(6, Mod.cmd | Mod.shift, "Refazer")),
            Preset("Salvar", "square.and.arrow.down", keys(1, Mod.cmd, "Salvar")),
        ]),
    ]

    /// Ícone da ação na interface.
    static func symbol(for action: Action) -> String {
        for g in groups { for p in g.items where p.action == action { return p.symbol } }
        switch action {
        case .keys: return "keyboard"
        case .media: return "speaker.wave.2"
        case .app: return "app.badge"
        }
    }
}

/// Aperta o atalho por você. Precisa da permissão de Acessibilidade.
enum ShortcutRunner {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    @discardableResult
    static func requestTrust() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func run(_ action: Action) {
        switch action {
        case .keys(let code, let flags, _):
            let source = CGEventSource(stateID: .hidSystemState)
            var f = flags
            if [123, 124, 125, 126].contains(code) { f |= Mod.fn }   // setas vêm com fn no teclado de verdade
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
                e?.flags = CGEventFlags(rawValue: f)
                e?.post(tap: .cghidEventTap)
            }
        case .media(let key, _):
            for down in [true, false] {
                let data1 = (key.rawValue << 16) | ((down ? 0xA : 0xB) << 8)
                let e = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                           modifierFlags: NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00),
                                           timestamp: 0, windowNumber: 0, context: nil,
                                           subtype: 8, data1: data1, data2: -1)
                e?.cgEvent?.post(tap: .cghidEventTap)
            }
        case .app(let path, _):
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path),
                                               configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// "⌃⌥⇧⌘" + nome da tecla.
    static func label(code: UInt16, flags: NSEvent.ModifierFlags, characters: String?) -> String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        let special: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "Espaço", 51: "⌫", 53: "⎋", 117: "⌦",
            123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        s += special[code] ?? (characters?.uppercased() ?? "?")
        return s
    }

    static func cgFlags(_ f: NSEvent.ModifierFlags) -> UInt64 {
        var r: UInt64 = 0
        if f.contains(.command) { r |= Mod.cmd }
        if f.contains(.shift) { r |= Mod.shift }
        if f.contains(.option) { r |= Mod.opt }
        if f.contains(.control) { r |= Mod.ctrl }
        return r
    }
}
