import AppKit
import SwiftUI
import MacSensesCore

/// Desenha a janela num PNG sem ligar o sensor (para conferir o visual).
@MainActor
func runSnapshot(path: String, arguments: [String]) {
    _ = NSApplication.shared
    let engine = Engine()
    engine.state.sensorAvailable = true
    engine.state.accessibilityOK = true
    engine.state.models = [:]
    engine.state.zoneModels = [:]
    engine.state.mode = .body
    engine.state.slots = [:]
    if arguments.contains("--demo") {
        engine.state.slots = [
            "left1": .keys(code: 126, flags: Mod.ctrl, label: "Mission Control"),
            "left2": .media(.playPause, label: "Tocar / pausar"),
            "right1": .keys(code: 21, flags: Mod.cmd | Mod.shift, label: "Captura de área"),
            "right3": .app(path: "/Applications/Safari.app", name: "Abrir Safari"),
        ]
        engine.state.models = ["mesa": TapModel(name: "mesa", meanLeft: [], meanRight: [], channelWeight: [], channelSeparation: [], withinScale: 1, accuracy: 0.94, minStrength: 0.04, strangeLimit: 5)]
        engine.state.pulses = [Pulse(side: .right, known: true)]
        engine.state.toast = Toast(text: "Direita · tap  →  Captura de área", side: .right)
        engine.state.report("Direita · \(force(0.31))", measures: "perfil mesa · placar +0,83 · estranheza 0,9")
    }
    if arguments.contains("--calib") {
        engine.state.calibration = Calibration(place: .lap, step: .left)
        engine.state.pulses = [Pulse(side: .left, known: true)]
    }
    if arguments.contains("--screen") {
        engine.state.mode = .screen
        let n = arguments.first { $0.hasPrefix("--grid=") }.flatMap { Int($0.dropFirst(7)) } ?? 4
        let grid = ZoneGrid(rawValue: n) ?? .four
        engine.state.grid = grid
        engine.state.models = [:]
        engine.state.slots = [:]
        if arguments.contains("--demo") {
            let acts: [Action] = [
                .keys(code: 123, flags: Mod.ctrl, label: "Mesa à esquerda"), .keys(code: 124, flags: Mod.ctrl, label: "Mesa à direita"),
                .media(.playPause, label: "Tocar / pausar"), .media(.volumeUp, label: "Volume +"), .media(.volumeDown, label: "Volume −"),
                .media(.mute, label: "Mudo"), .keys(code: 126, flags: Mod.ctrl, label: "Mission Control"),
                .app(path: "/Applications/Safari.app", name: "Abrir Safari"), .media(.next, label: "Próxima faixa"),
            ]
            for z in 0..<grid.count where z != 2 { engine.state.slots[grid.slotKey(z)] = acts[z % acts.count] }
            var samples: [[[Double]]] = []
            for z in 0..<grid.count {
                samples.append((0..<5).map { i in
                    var f = [Double](repeating: 0, count: TapDetector.featureCount)
                    for k in 0..<f.count { f[k] = sin(Double(k) * 0.3 + Double(z)) * 0.5 + Double((k * 7 + i * 13) % 10) * 0.01 }
                    return ZoneModel.features(f, strength: 0.05)
                })
            }
            if let m = ZoneModel.train(name: "mesa", grid: grid, samples: samples) {
                engine.state.zoneModels[AppState.zoneKey(grid, .desk)] = m
            }
            engine.state.pulses = [Pulse(zone: 1, known: true)]
            engine.state.toast = Toast(text: "\(grid.name(1))  →  \(acts[1].title)", side: nil)
            engine.state.report("\(grid.name(1)) · \(force(0.041, digits: 3))", measures: "perfil mesa · margem 0,62 · estranheza 1,1")
        }
        if arguments.contains("--calib") {
            var cal = Calibration(place: .desk, step: .zone)
            cal.mode = .screen; cal.grid = grid; cal.zone = min(2, grid.count - 1)
            cal.zoneTaps = Array(repeating: [], count: grid.count)
            engine.state.calibration = cal
        }
    }
    if let t = arguments.first(where: { $0.hasPrefix("--tab=") }) {
        switch t.dropFirst(6) {
        case "edges":
            engine.state.tab = .edges
            if arguments.contains("--demo") {
                engine.state.edgeActions = [.left: .brightness, .right: .volume, .bottom: .tracks]
                engine.state.liveTouches = [TouchPoint(id: 1, x: 0.955, y: 0.62)]
                engine.state.activeEdge = .right
                engine.state.lastEdgeStep = "Volume +"
            }
        case "sensors":
            engine.state.tab = .sensors
            engine.state.lidAngle = 113
            engine.state.liveAccel = Vec3(0.012, -0.004, -0.998)
            engine.state.liveGyro = Vec3(0.3, -0.1, 0.2)
            engine.state.liveTouches = [TouchPoint(id: 1, x: 0.4, y: 0.5)]
        default: break
        }
    }
    let dark = arguments.contains("--dark")
    let host = NSHostingView(rootView: RootView(engine: engine))
    host.frame = NSRect(x: 0, y: 0, width: 760, height: 744)
    let window = NSWindow(contentRect: host.frame, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.titlebarAppearsTransparent = true
    window.contentView = host
    window.orderBack(nil)
    host.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.6))
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
