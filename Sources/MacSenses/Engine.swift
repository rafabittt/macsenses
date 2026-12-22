import AppKit
import Foundation
import MacSensesCore

/// Liga tudo: sensor → detector → classificador (esquerda/direita ou zona) → agrupador → atalho,
/// e o trackpad → bordas → brilho/volume/etc.
@MainActor
final class Engine {
    let state = AppState()
    let sensor = MotionSensor()
    let detector = TapDetector()
    let grouper = GestureGrouper()
    private let keys = KeyMonitor()
    private var lastKeyAt = -10.0
    let trackpad = TrackpadReader()
    let slider = EdgeSlider()
    private let hold = PointerHold()
    private let lid = LidSensor()
    /// Fim do último deslize na borda: o toque háptico do trackpad também balança o Mac,
    /// então batidas logo depois são ignoradas.
    private var edgeQuietUntil = -10.0
    private var tickTimer: Timer?
    /// O Mac (ou a tela) dormiu: sensor desligado até acordar.
    private var suspended = false
    private var lastTouchPush = 0.0
    private var trace = [Double](repeating: 0, count: 150)
    private var pollTimer: DispatchSourceTimer?
    private var permissionTimer: Timer?
    private var meter = 0.0

    /// Avisa a barra de menus para piscar o ícone.
    var onActivity: (() -> Void)?

    init() {
        state.load()
        state.sensorAvailable = MotionSensor.isAvailable
        applyDetectorSettings()
        grouper.hasAction = { [weak self] side, count in
            self?.state.slots[AppState.slotKey(side, count)] != nil
        }
        keys.onKey = { [weak self] in self?.lastKeyAt = MotionSensor.now() }

        slider.isEnabled = { [weak self] e in (self?.state.edgeAction(e) ?? .off) != .off }
        slider.stepSize = { [weak self] e in self?.state.edgeAction(e).stepSize ?? 1 }
        trackpad.onFrame = { [weak self] touches in self?.handleTouches(touches) }
        state.trackpadAvailable = TrackpadReader.isAvailable

        let detector = self.detector
        sensor.onAccel = { t, v in detector.feedAccel(t, v) }
        sensor.onGyro = { t, v in detector.feedGyro(t, v) }
        detector.onTap = { [weak self] event in
            DispatchQueue.main.async { self?.handle(event) }
        }
    }

    func start() {
        refreshPermissions()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissions() }
        }
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        observeSleep()
        applyRunning()
        applyTrackpad()
        state.lidAngle = lid.read()
    }

    // MARK: Sono, vigia do sensor e leituras ao vivo

    /// Desliga o sensor quando o Mac ou a tela dormem e religa ao acordar. Depois de dormir, o driver
    /// do sensor às vezes volta parado; religar do zero resolve.
    private func observeSleep() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.suspend(true) }
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.suspend(false) }
            }
        }
    }

    private func suspend(_ on: Bool) {
        guard suspended != on else { return }
        suspended = on
        if on {
            if sensor.isRunning { sensor.stop() }
            grouper.reset()
            trackpad.stop(); hold.stop()
        } else {
            applyRunning()
            applyTrackpad()
        }
    }

    /// A cada segundo: confere se o sensor ainda manda dados e atualiza o que a janela mostra.
    private func tick() {
        if sensor.isRunning {
            let silent = MotionSensor.now() - sensor.lastSampleTime
            state.sensorStalled = silent > 3
            if silent > 3 {
                sensor.stop()
                detector.reset()
                if !sensor.start() { state.sensorAvailable = false }
            }
        } else {
            state.sensorStalled = false
        }
        if state.windowVisible {
            state.lidAngle = lid.read()
        }
    }

    /// Leituras cruas para a aba Sensores (chamado pela própria tela, só quando ela está visível).
    func sampleLive() {
        if sensor.isRunning {
            state.liveAccel = sensor.latestAccel
            state.liveGyro = sensor.latestGyro
        } else {
            state.liveAccel = nil; state.liveGyro = nil
        }
    }

    /// Traço da vibração para a janela: guarda o pico de cada quadro (~30 por segundo).
    func traceSamples() -> [Double] {
        trace.removeFirst()
        trace.append(sensor.isRunning ? detector.takePeak() : 0)
        return trace
    }

    // MARK: Bordas do trackpad

    func applyTrackpad() {
        let want = state.edgesEnabled && !suspended && TrackpadReader.isAvailable
        if want, !trackpad.isRunning {
            state.trackpadAvailable = trackpad.start()
        } else if !want, trackpad.isRunning {
            trackpad.stop()
            endEdge()
        }
        if want, state.edgeHoldCursor, ShortcutRunner.isTrusted { hold.start() } else { hold.stop() }
    }

    func setEdgesEnabled(_ on: Bool) { state.edgesEnabled = on; state.save(); applyTrackpad() }
    func setEdgeHoldCursor(_ on: Bool) { state.edgeHoldCursor = on; state.save(); applyTrackpad() }
    func setEdgeAction(_ a: EdgeAction, for e: TrackpadEdge) {
        state.edgeActions[e] = a
        state.save()
        slider.reset()
    }

    private func handleTouches(_ touches: [TouchPoint]) {
        for ev in slider.update(touches) {
            switch ev {
            case .began(let e):
                state.activeEdge = e
                hold.holding = state.edgeHoldCursor
            case .step(let e, let dir):
                guard let pair = state.edgeAction(e).actions else { continue }
                let action = dir > 0 ? pair.up : pair.down
                ShortcutRunner.run(action)
                state.lastEdgeStep = action.title
                // Um "clique" leve no próprio trackpad a cada passo.
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                edgeQuietUntil = MotionSensor.now() + 0.4
            case .ended:
                endEdge()
            }
        }
        // A janela mostra os dedos ao vivo, no máximo 30 vezes por segundo e só se estiver aberta.
        let now = MotionSensor.now()
        if state.windowVisible, state.tab != .taps, now - lastTouchPush > 1.0 / 30 || touches.isEmpty {
            lastTouchPush = now
            if state.liveTouches != touches { state.liveTouches = touches }
        }
    }

    private func endEdge() {
        hold.holding = false
        if state.activeEdge != nil { state.activeEdge = nil }
        edgeQuietUntil = MotionSensor.now() + 0.4
    }

    // MARK: Ligar / desligar

    private func applyRunning() {
        let shouldRun = (state.enabled || state.calibration != nil) && state.sensorAvailable && !suspended
        if shouldRun {
            if !sensor.isRunning {
                detector.reset()
                if !sensor.start() { state.sensorAvailable = false }
            }
        } else if sensor.isRunning {
            sensor.stop()
            grouper.reset()
        }
    }

    func setEnabled(_ on: Bool) {
        state.enabled = on
        state.save()
        applyRunning()
    }

    func setSensitivity(_ v: Double) {
        state.currentSensitivity = v
        applyDetectorSettings()
        state.save()
    }

    /// Limites do detector que dependem do modo (corpo ou tela).
    private func applyDetectorSettings() {
        detector.threshold = state.threshold
        detector.maxTailRatio = state.mode == .body ? 0.6 : 0.85
    }

    func setMode(_ mode: Mode) {
        guard state.calibration == nil, mode != state.mode else { return }
        state.mode = mode
        grouper.reset()
        pollTimer?.cancel()
        applyDetectorSettings()
        state.save()
    }

    func setGrid(_ grid: ZoneGrid) {
        guard state.calibration == nil, grid != state.grid else { return }
        state.grid = grid
        state.save()
    }

    func setSound(_ on: Bool) { state.soundOn = on; state.save() }

    func setIgnoreTyping(_ on: Bool) {
        state.ignoreTyping = on
        state.save()
        if on, !KeyMonitor.hasPermission { KeyMonitor.requestPermission() }
        refreshPermissions()
    }

    func refreshPermissions() {
        let wasTrusted = state.accessibilityOK
        state.accessibilityOK = ShortcutRunner.isTrusted
        if state.accessibilityOK != wasTrusted { applyTrackpad() }
        if state.ignoreTyping && KeyMonitor.hasPermission {
            state.typingGuardActive = keys.isRunning || keys.start()
        } else {
            if keys.isRunning { keys.stop() }
            state.typingGuardActive = false
        }
    }

    func requestInputMonitoring() {
        KeyMonitor.requestPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func requestAccessibility() {
        ShortcutRunner.requestTrust()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Ações dos gestos

    func setAction(_ action: Action?, for slot: String) {
        state.slots[slot] = action
        state.save()
    }

    func test(slot: String) {
        if let a = state.slots[slot] { ShortcutRunner.run(a) }
    }

    // MARK: Medidor ao vivo

    /// Vibração atual, de 0 a 1 em escala logarítmica, com queda suave (para o medidor da tela).
    func meterValue() -> (level: Double, threshold: Double) {
        func scale(_ g: Double) -> Double { min(1, max(0, (log10(max(g, 1e-4)) + 3) / 2.5)) }
        meter = max(scale(detector.level), meter - 0.04)
        return (meter, scale(state.threshold))
    }

    // MARK: Batida chegou

    private func handle(_ e: TapEvent) {
        guard state.enabled || state.calibration != nil else { return }
        onActivity?()

        if !e.accepted {
            state.report("ignorada (\(e.rejectReason ?? "não parece batida"))")
            if state.calibration != nil { state.calibration?.hint = "Isso não pareceu uma batida (\(e.rejectReason ?? "vibração estranha")). Bata seco e solte rápido." }
            return
        }

        let dt = e.time - lastKeyAt
        if state.ignoreTyping, state.typingGuardActive, dt > -0.06, dt < 0.30, state.calibration == nil {
            state.report("ignorada (você estava digitando ou clicando)")
            return
        }
        if state.activeEdge != nil || e.time < edgeQuietUntil {
            state.report("ignorada (dedo deslizando na borda do trackpad)")
            return
        }

        if state.calibration != nil { handleCalibration(e); return }
        if state.mode == .screen { handleScreenTap(e); return }

        guard let c = TapClassifier.classify(e.features, strength: e.strength, models: Array(state.models.values)) else { return }
        let measures = bodyMeasures(c)
        state.activeProfile = c.profile
        guard let side = c.side else {
            state.report("ignorada (não parece nem esquerda nem direita)", measures: measures)
            return
        }
        state.report("\(sideName(side)) · \(force(e.strength))", measures: measures)
        state.lastHitAt = Date()
        pulse(side, known: true)
        for g in grouper.tap(side, at: e.time) { fire(g) }
        schedulePoll()
    }

    /// Modo tela: descobre em que zona da tela o dedo bateu e roda a ação dela (sem esperar tap duplo).
    private func handleScreenTap(_ e: TapEvent) {
        let grid = state.grid
        let x = ZoneModel.features(e.features, strength: e.strength)
        guard let c = ZoneClassifier.classify(x, strength: e.strength, models: state.currentZoneModels) else {
            state.report("ignorada (falta calibrar a tela em \(grid.count) zonas)")
            return
        }
        state.activeProfile = c.profile
        let measures = zoneMeasures(c)
        guard let zone = c.zone else {
            state.report("ignorada (não deu para ter certeza da zona)", measures: measures)
            return
        }
        state.report("\(grid.name(c.best)) · \(force(e.strength, digits: 3))", measures: measures)
        state.lastHitAt = Date()
        pulse(zone: zone)
        let name = grid.name(zone)
        guard let action = state.slots[grid.slotKey(zone)] else {
            showToast(name, side: nil)
            return
        }
        ShortcutRunner.run(action)
        if state.soundOn { NSSound(named: "Tink")?.play() }
        showToast("\(name)  →  \(action.title)", side: nil)
    }

    private func schedulePoll() {
        pollTimer?.cancel()
        guard let deadline = grouper.deadline else { return }
        let wait = max(0.001, deadline - MotionSensor.now() + 0.005)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + wait)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            MainActor.assumeIsolated {
                if let g = self.grouper.poll(at: MotionSensor.now()) { self.fire(g) }
                self.schedulePoll()
            }
        }
        timer.resume()
        pollTimer = timer
    }

    private func fire(_ g: Gesture) {
        let key = AppState.slotKey(g.side, g.count)
        let words = tapWords(g.count)
        guard let action = state.slots[key] else {
            showToast("\(sideName(g.side)) · \(words)", side: g.side)
            return
        }
        ShortcutRunner.run(action)
        if state.soundOn { NSSound(named: "Tink")?.play() }
        showToast("\(sideName(g.side)) · \(words)  →  \(action.title)", side: g.side)
    }

    // MARK: Visual

    private func pulse(_ side: Side, known: Bool) {
        let p = Pulse(side: side, known: known)
        state.pulses.append(p)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.state.pulses.removeAll { $0.id == p.id }
        }
    }

    private func pulse(zone: Int) {
        let p = Pulse(zone: zone, known: true)
        state.pulses.append(p)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.state.pulses.removeAll { $0.id == p.id }
        }
    }

    private func showToast(_ text: String, side: Side?) {
        let t = Toast(text: text, side: side)
        state.toast = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            if self?.state.toast?.id == t.id { self?.state.toast = nil }
        }
    }

    // MARK: Calibragem

    /// Começa a calibragem do modo atual (corpo: esquerda/direita; tela: uma zona por vez).
    func beginCalibration(_ place: Place) {
        var cal = Calibration(place: place)
        cal.mode = state.mode
        cal.grid = state.grid
        cal.zoneTaps = Array(repeating: [], count: state.grid.count)
        state.calibration = cal
        grouper.reset()
        applyRunning()
        startCalibrationSteps()
    }

    func startCalibrationSteps() {
        state.calibration?.step = state.mode == .body ? .left : .zone
        state.calibration?.zone = 0
        state.calibration?.hint = ""
    }

    func cancelCalibration() {
        state.calibration = nil
        applyRunning()
    }

    func finishCalibration() {
        state.calibration = nil
        applyRunning()
    }

    func removeProfile(_ place: Place) {
        state.models[place.rawValue] = nil
        state.zoneModels[AppState.zoneKey(state.grid, place)] = nil
        state.save()
    }

    /// Batida leve demais para a calibragem: o lado fica difícil de distinguir.
    private static let minCalibrationStrength = 0.05
    /// Na tela o Mac mexe bem menos (e quanto maior e mais pesado o Mac, menos ainda).
    private static let minZoneCalibrationStrength = 0.012

    private func handleCalibration(_ e: TapEvent) {
        guard var cal = state.calibration else { return }
        cal.hint = ""
        let minStrength = cal.step == .zone ? Self.minZoneCalibrationStrength : Self.minCalibrationStrength
        if cal.step == .left || cal.step == .right || cal.step == .zone, e.strength < minStrength {
            cal.hint = cal.step == .zone ? "Essa foi fraca demais para eu sentir. Um toque seco, um pouquinho mais firme."
                                         : "Essa foi leve demais. Bata um pouco mais firme."
            state.calibration = cal
            return
        }
        switch cal.step {
        case .intro:
            return
        case .left:
            cal.left.append(e)
            state.calibration = cal
            pulse(.left, known: true)
            if cal.left.count >= Calibration.needed {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.state.calibration?.step = .right
                }
            }
        case .right:
            cal.right.append(e)
            state.calibration = cal
            pulse(.right, known: true)
            if cal.right.count >= Calibration.needed {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.trainModel() }
            }
        case .zone:
            let z = cal.zone
            guard z < cal.zoneTaps.count else { return }
            cal.zoneTaps[z].append(e)
            cal.hint = force(e.strength, digits: 3)
            state.calibration = cal
            pulse(zone: z)
            if cal.zoneTaps[z].count >= Calibration.neededPerZone {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.nextZone(after: z) }
            }
        case .test:
            if cal.mode == .screen {
                let x = ZoneModel.features(e.features, strength: e.strength)
                guard let c = ZoneClassifier.classify(x, strength: e.strength, models: state.currentZoneModels) else { return }
                cal.testTotal += 1
                if let zone = c.zone {
                    cal.testKnown += 1
                    pulse(zone: zone)
                    cal.hint = "Entendi: \(cal.grid.name(zone))"
                } else {
                    cal.hint = "Não deu para ter certeza da zona. Bata mais perto do meio dela."
                }
                state.report("\(c.zone.map(cal.grid.name) ?? "ignorada") · \(force(e.strength, digits: 3))", measures: zoneMeasures(c))
                state.calibration = cal
                return
            }
            guard let c = TapClassifier.classify(e.features, strength: e.strength, models: Array(state.models.values)) else { return }
            cal.testTotal += 1
            if let side = c.side { cal.testKnown += 1; pulse(side, known: true) } else { cal.hint = "Não reconheci esse toque (nem esquerda, nem direita)." }
            state.report((c.side.map(sideName) ?? "ignorada") + " · " + force(e.strength), measures: bodyMeasures(c))
            state.calibration = cal
        }
    }

    private func nextZone(after z: Int) {
        guard var cal = state.calibration, cal.step == .zone, cal.zone == z else { return }
        if z + 1 < cal.grid.count {
            cal.zone = z + 1
            cal.hint = ""
            state.calibration = cal
        } else {
            trainZoneModel()
        }
    }

    private func trainModel() {
        guard var cal = state.calibration, cal.step == .right else { return }
        let all = cal.left + cal.right
        guard var model = TapModel.train(name: cal.place.rawValue, left: cal.left.map(\.features), right: cal.right.map(\.features),
                                         strengths: all.map(\.strength)) else {
            cal.hint = "Poucas batidas válidas. Vamos de novo."
            cal.step = .left; cal.left = []; cal.right = []
            state.calibration = cal
            return
        }
        model.restNoise = detector.restNoise
        state.models[cal.place.rawValue] = model
        state.save()
        dump(cal, model)
        cal.step = .test
        state.calibration = cal
    }

    private func trainZoneModel() {
        guard var cal = state.calibration, cal.step == .zone else { return }
        let samples = cal.zoneTaps.map { $0.map { ZoneModel.features($0.features, strength: $0.strength) } }
        let strengths = cal.zoneTaps.flatMap { $0.map(\.strength) }
        guard var model = ZoneModel.train(name: cal.place.rawValue, grid: cal.grid, samples: samples, strengths: strengths) else {
            cal.hint = "Poucas batidas válidas. Vamos de novo."
            cal.zone = 0
            cal.zoneTaps = Array(repeating: [], count: cal.grid.count)
            state.calibration = cal
            return
        }
        model.restNoise = detector.restNoise
        model.lidAngle = lid.read()
        state.zoneModels[AppState.zoneKey(cal.grid, cal.place)] = model
        state.save()
        dumpZones(cal, model)
        cal.step = .test
        cal.hint = ""
        state.calibration = cal
    }

    private func bodyMeasures(_ c: Classification) -> String {
        "perfil \(c.profile ?? "?") · placar \(reading(c.score)) · estranheza \(reading(c.strangeness, digits: 1, signed: false))"
    }

    private func zoneMeasures(_ c: ZoneClassification) -> String {
        "perfil \(c.profile ?? "?") · margem \(reading(c.margin, signed: false)) · estranheza \(reading(c.strangeness, digits: 1, signed: false))"
    }

    private static var supportDir: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("MacSenses", isDirectory: true)
    }

    private struct Row: Codable { var strength: Double; var features: [Double]; var accel: [[Double]]; var gyro: [[Double]] }
    private static func rows(_ events: [TapEvent]) -> [Row] {
        events.map { Row(strength: $0.strength, features: $0.features,
                         accel: $0.accelWindow.map { [$0.x, $0.y, $0.z] },
                         gyro: $0.gyroWindow.map { [$0.x, $0.y, $0.z] }) }
    }

    private static func write<T: Encodable>(_ value: T, to name: String) {
        guard let dir = supportDir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]; enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(value) { try? data.write(to: dir.appendingPathComponent(name)) }
    }

    /// Guarda as batidas da calibragem em disco (só no seu Mac) para diagnóstico.
    private func dump(_ cal: Calibration, _ model: TapModel) {
        struct Dump: Codable { var date: Date; var profile: String; var threshold: Double; var accuracy: Double; var restNoise: Double; var left: [Row]; var right: [Row] }
        let d = Dump(date: Date(), profile: model.name, threshold: state.threshold, accuracy: model.accuracy,
                     restNoise: model.restNoise, left: Self.rows(cal.left), right: Self.rows(cal.right))
        Self.write(d, to: "calibracao-\(model.name).json")
    }

    private func dumpZones(_ cal: Calibration, _ model: ZoneModel) {
        struct Dump: Codable { var date: Date; var profile: String; var zones: Int; var threshold: Double; var accuracy: Double; var zoneAccuracy: [Double]; var restNoise: Double; var taps: [[Row]] }
        let d = Dump(date: Date(), profile: model.name, zones: cal.grid.count, threshold: state.threshold,
                     accuracy: model.accuracy, zoneAccuracy: model.zoneAccuracy, restNoise: model.restNoise,
                     taps: cal.zoneTaps.map { Self.rows($0) })
        Self.write(d, to: "calibracao-tela\(cal.grid.count)-\(model.name).json")
    }
}
