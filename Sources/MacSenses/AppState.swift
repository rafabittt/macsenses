import Foundation
import Observation
import MacSensesCore

struct Pulse: Identifiable {
    let id = UUID()
    /// Lado do corpo do Mac (modo "corpo") ou zona da tela (modo "tela").
    let side: Side?
    let zone: Int?
    let known: Bool
    init(side: Side, known: Bool) { self.side = side; zone = nil; self.known = known }
    init(zone: Int, known: Bool) { side = nil; self.zone = zone; self.known = known }
}

struct Toast: Identifiable {
    let id = UUID()
    let text: String
    let side: Side?
}

enum CalibrationStep { case intro, left, right, zone, test }

/// Abas da janela.
enum Tab: String, CaseIterable {
    case taps, edges, sensors
    var title: String {
        switch self {
        case .taps: return "Batidas"
        case .edges: return "Bordas do trackpad"
        case .sensors: return "Sensores"
        }
    }
}

/// Onde o MacSenses escuta as batidas: nas laterais do trackpad ou na tela do Mac.
enum Mode: String, Codable, CaseIterable {
    case body, screen
    var title: String { self == .body ? "No corpo" : "Na tela" }
}

/// Onde o Mac está: cada situação vibra de um jeito, então cada uma tem a sua calibragem.
enum Place: String, CaseIterable, Codable {
    case desk = "mesa", lap = "colo"
    var title: String { self == .desk ? "mesa" : "colo" }
    var phrase: String { self == .desk ? "na mesa" : "no colo" }
}

struct Calibration {
    var mode: Mode = .body
    var place: Place = .desk
    var step: CalibrationStep = .intro
    var left: [TapEvent] = []
    var right: [TapEvent] = []
    /// Modo tela: divisão em calibragem, zona da vez e as batidas já gravadas de cada zona.
    var grid: ZoneGrid = .four
    var zone = 0
    var zoneTaps: [[TapEvent]] = []
    var hint = ""
    var testTotal = 0
    var testKnown = 0
    static let needed = 6
    static let neededPerZone = 5
    var zoneCount: Int { zone < zoneTaps.count ? zoneTaps[zone].count : 0 }
}

/// Tudo o que a interface mostra. Só mexe na thread principal.
@Observable
final class AppState {
    // Preferências (salvas)
    var enabled = true
    var sensitivity = 0.5
    var soundOn = true
    var ignoreTyping = true
    var slots: [String: Action] = [:]
    var models: [String: TapModel] = [:]
    var mode: Mode = .body
    var grid: ZoneGrid = .four
    /// Sensibilidade do modo tela (a tela mexe o Mac bem menos que bater no corpo).
    var screenSensitivity = 0.7
    /// Calibragens da tela: chave "<zonas>.<perfil>", por exemplo "9.mesa".
    var zoneModels: [String: ZoneModel] = [:]

    // Bordas do trackpad
    var edgesEnabled = true
    var edgeHoldCursor = true
    var edgeActions: [TrackpadEdge: EdgeAction] = [.left: .brightness, .right: .volume]
    func edgeAction(_ e: TrackpadEdge) -> EdgeAction { edgeActions[e] ?? .off }

    // Ao vivo
    var tab: Tab = .taps
    /// A janela está na tela? Sem janela, nada de redesenhar (economiza bateria).
    var windowVisible = false
    var trackpadAvailable = true
    var liveTouches: [TouchPoint] = []
    var activeEdge: TrackpadEdge?
    var lastEdgeStep = ""
    var liveAccel: Vec3?
    var liveGyro: Vec3?
    var lidAngle: Double?
    var sensorStalled = false
    /// Instante da última batida reconhecida (o ponto de status pisca).
    var lastHitAt = Date.distantPast
    var sensorAvailable = true
    var accessibilityOK = false
    var typingGuardActive = false
    var pulses: [Pulse] = []
    var toast: Toast?
    /// Resultado da última batida em poucas palavras (rodapé).
    var lastDetail = ""
    /// As medidas dessa batida, para diagnóstico (aparecem ao parar o cursor no rodapé).
    var lastMeasures = ""
    var calibration: Calibration?
    /// Perfil que combinou com a última batida (mesa ou colo).
    var activeProfile: String?
    var isCalibrated: Bool { mode == .body ? !models.isEmpty : !currentZoneModels.isEmpty }

    static func zoneKey(_ grid: ZoneGrid, _ place: Place) -> String { "\(grid.rawValue).\(place.rawValue)" }
    var currentZoneModels: [ZoneModel] { zoneModels.values.filter { $0.grid == grid } }
    func zoneModel(_ place: Place) -> ZoneModel? { zoneModels[Self.zoneKey(grid, place)] }

    var currentSensitivity: Double {
        get { mode == .body ? sensitivity : screenSensitivity }
        set { if mode == .body { sensitivity = newValue } else { screenSensitivity = newValue } }
    }
    var recordingSlot: String?

    static func slotKey(_ side: Side, _ count: Int) -> String { "\(side.rawValue)\(count)" }

    /// Limite de vibração (g) que a sensibilidade escolhida representa. Escala logarítmica:
    /// 0 → 0,25 g (só batida forte); 1 → 0,02 g (qualquer toque).
    var threshold: Double {
        mode == .body ? 0.25 * pow(0.08, sensitivity)
                      : 0.12 * pow(0.08, screenSensitivity)   // tela: 0 → 0,12 g; 1 → 0,0096 g
    }

    /// Mostra no rodapé o que houve com a última batida.
    func report(_ detail: String, measures: String = "") { lastDetail = detail; lastMeasures = measures }

    // MARK: Persistência

    private struct Saved: Codable {
        var enabled = true
        var sensitivity = 0.5
        var soundOn = true
        var ignoreTyping = true
        var slots: [String: Action] = [:]
        var models: [String: TapModel] = [:]
        // Campos novos são opcionais para ler arquivos salvos por versões que ainda não tinham a tela.
        var mode: Mode?
        var grid: ZoneGrid?
        var screenSensitivity: Double?
        var zoneModels: [String: ZoneModel]?
        var edgesEnabled: Bool?
        var edgeHoldCursor: Bool?
        var edgeActions: [String: EdgeAction]?
    }

    /// Formato antigo (quando o app se chamava Toc): só os ajustes, sem as calibragens (mudaram de formato).
    private struct LegacySaved: Codable {
        var enabled = true
        var sensitivity = 0.5
        var soundOn = true
        var ignoreTyping = true
        var slots: [String: Action] = [:]
    }

    private static let defaultsKey = "macsenses.settings.v1"

    private func apply(_ data: Data) -> Bool {
        if let s = try? JSONDecoder().decode(Saved.self, from: data) {
            enabled = s.enabled; sensitivity = s.sensitivity; soundOn = s.soundOn
            ignoreTyping = s.ignoreTyping; slots = s.slots; models = s.models
            mode = s.mode ?? .body; grid = s.grid ?? .four
            screenSensitivity = s.screenSensitivity ?? 0.7; zoneModels = s.zoneModels ?? [:]
            edgesEnabled = s.edgesEnabled ?? true; edgeHoldCursor = s.edgeHoldCursor ?? true
            if let e = s.edgeActions {
                edgeActions = Dictionary(uniqueKeysWithValues: e.compactMap { k, v in TrackpadEdge(rawValue: k).map { ($0, v) } })
            }
            return true
        }
        return false
    }

    func load() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Self.defaultsKey), apply(data) { return }
        // Primeira abertura como MacSenses: traz tudo do Tapinha (atalhos, calibragens, ajustes).
        if let old = UserDefaults(suiteName: "br.tapinha.app")?.data(forKey: "tapinha.settings.v2"), apply(old) {
            save()
            return
        }
        // Primeira abertura depois do rename: traz os atalhos já escolhidos no Toc.
        if let old = UserDefaults(suiteName: "br.toc.app")?.data(forKey: "toc.settings.v1"),
           let s = try? JSONDecoder().decode(LegacySaved.self, from: old) {
            enabled = s.enabled; sensitivity = s.sensitivity; soundOn = s.soundOn
            ignoreTyping = s.ignoreTyping; slots = s.slots
            save()
        }
    }

    func save() {
        let s = Saved(enabled: enabled, sensitivity: sensitivity, soundOn: soundOn,
                      ignoreTyping: ignoreTyping, slots: slots, models: models,
                      mode: mode, grid: grid, screenSensitivity: screenSensitivity, zoneModels: zoneModels,
                      edgesEnabled: edgesEnabled, edgeHoldCursor: edgeHoldCursor,
                      edgeActions: Dictionary(uniqueKeysWithValues: edgeActions.map { ($0.key.rawValue, $0.value) }))
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: Self.defaultsKey) }
    }
}
