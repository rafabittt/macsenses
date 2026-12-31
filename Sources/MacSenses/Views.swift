import AppKit
import MacSensesCore
import SwiftUI

// MARK: - Janela principal

let contentWidth: CGFloat = 696

struct RootView: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(engine: engine)
                .padding(.top, 30)
            NoticeArea(engine: engine)
            HStack {
                Picker("Seção", selection: Binding(get: { state.tab }, set: { state.tab = $0 })) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 430)
                .disabled(state.calibration != nil)
                Spacer()
            }
            .padding(.top, 16)
            Group {
                switch state.tab {
                case .taps: TapsTab(engine: engine)
                case .edges: EdgesTab(engine: engine)
                case .sensors: SensorsTab(engine: engine)
                }
            }
            .padding(.top, 14)
            .frame(maxHeight: .infinity, alignment: .top)
            FooterBar(engine: engine)
        }
        .padding(.horizontal, 32)
        .frame(width: 760, height: 744)
        .background(Theme.bg)
        .foregroundStyle(Theme.ink)
        .tint(Theme.accentInk)
        .sheet(isPresented: Binding(get: { state.recordingSlot != nil }, set: { if !$0 { state.recordingSlot = nil } })) {
            if let slot = state.recordingSlot { RecorderSheet(engine: engine, slot: slot) }
        }
    }
}

struct HeaderView: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        HStack(spacing: 12) {
            BrandMark(size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("MacSenses").font(Theme.ui(19, .semibold))
                Text("o Mac sente seus toques").font(Theme.ui(12)).foregroundStyle(Theme.secondary)
            }
            Spacer()
            HStack(spacing: 7) {
                LiveDot(engine: engine)
                Text(statusWord).font(Theme.ui(12, .medium)).foregroundStyle(Theme.secondary)
            }
            Toggle("Batidas", isOn: Binding(get: { state.enabled }, set: { engine.setEnabled($0) }))
                .toggleStyle(.switch).labelsHidden().tint(Theme.accent)
                .help(state.enabled ? "Desligar as batidas" : "Ligar as batidas")
        }
    }

    private var statusWord: String {
        if !state.sensorAvailable { return "Sem sensor de movimento" }
        if state.sensorStalled { return "Religando o sensor" }
        if !state.enabled { return "Batidas desligadas" }
        if !state.isCalibrated { return "Falta calibrar" }
        return "Ouvindo"
    }
}

/// Ponto de status. Pisca uma vez a cada batida reconhecida (não fica pulsando à toa).
struct LiveDot: View {
    let engine: Engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var state: AppState { engine.state }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .keyframeAnimator(initialValue: 1.0, trigger: state.lastHitAt) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(reduceMotion ? 1 : 1.8, duration: 0.08)
                    CubicKeyframe(1, duration: 0.28)
                }
            }
    }

    private var color: Color {
        if !state.sensorAvailable { return Theme.bad }
        if !state.enabled { return Theme.muted }
        return state.isCalibrated ? Theme.accent : Theme.muted
    }
}

struct NoticeArea: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        if !state.sensorAvailable {
            NoticeBar(text: "Sensor de movimento não detectado. As batidas não funcionam no MacBook Air M1 e no MacBook Pro de 13″ M1 de 2020. As bordas do trackpad continuam funcionando.",
                      button: nil, action: {})
                .padding(.top, 14)
        } else if !state.accessibilityOK {
            NoticeBar(text: "Para apertar atalhos, mudar brilho e volume, o MacSenses precisa da permissão de Acessibilidade",
                      button: "Permitir", action: { engine.requestAccessibility() })
                .padding(.top, 14)
        }
    }
}

struct NoticeBar: View {
    let text: String
    let button: String?
    let action: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.accentInk)
            Text(text).font(Theme.ui(12)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let button { Button(button, action: action).buttonStyle(PrimaryButton()) }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.accent.opacity(0.16)))
    }
}

// MARK: - Aba Batidas

struct TapsTab: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        VStack(spacing: 12) {
            ModeBar(engine: engine)
            Group {
                if state.mode == .body { DeckView(engine: engine) } else { ScreenDeckView(engine: engine) }
            }
            TraceStrip(engine: engine)
            Group {
                if state.calibration != nil {
                    CalibrationPanel(engine: engine)
                } else if !state.isCalibrated {
                    FirstRunPanel(engine: engine)
                } else if state.mode == .body {
                    SlotsView(engine: engine)
                } else {
                    ScreenInfoPanel(engine: engine)
                }
            }
            .frame(height: 136)
            SettingsRow(engine: engine)
        }
        .frame(width: contentWidth)
    }
}

struct ModeBar: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        HStack(spacing: 12) {
            Picker("Modo", selection: Binding(get: { state.mode }, set: { engine.setMode($0) })) {
                ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 190)
            if state.mode == .screen {
                Picker("Zonas da tela", selection: Binding(get: { state.grid }, set: { engine.setGrid($0) })) {
                    ForEach(ZoneGrid.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 230)
            }
            Spacer()
            Text(profilesText).font(Theme.ui(12)).foregroundStyle(Theme.secondary).lineLimit(1)
            Menu {
                ForEach(Place.allCases, id: \.self) { place in
                    Button((hasProfile(place) ? "Refazer " : "Calibrar ") + place.phrase) { engine.beginCalibration(place) }
                }
            } label: {
                Text("Calibrar")
            }
            .fixedSize()
        }
        .disabled(state.calibration != nil)
    }

    private func hasProfile(_ place: Place) -> Bool {
        state.mode == .body ? state.models[place.rawValue] != nil : state.zoneModel(place) != nil
    }

    private var profilesText: String {
        let done = Place.allCases.filter(hasProfile).map(\.title)
        return done.isEmpty ? "Sem calibragem" : "Calibrado: " + done.joined(separator: " e ")
    }
}

// MARK: Traço da vibração (a assinatura do app)

/// O que o acelerômetro sente agora, como um sismógrafo. A linha tracejada é o limite: o que passa dela
/// vira candidata a batida e ganha a cor.
struct TraceStrip: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        HStack(spacing: 12) {
            Text("Vibração").font(Theme.ui(12, .medium)).foregroundStyle(Theme.secondary).frame(width: 62, alignment: .leading)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !state.windowVisible || state.tab != .taps)) { _ in
                let samples = engine.traceSamples()
                let limit = state.threshold
                HStack(spacing: 12) {
                    TraceCanvas(samples: samples, threshold: limit)
                    Text(reading(samples.suffix(6).max() ?? 0, digits: 3, signed: false) + " g")
                        .font(Theme.mono(11)).foregroundStyle(Theme.secondary)
                        .frame(width: 64, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(width: contentWidth, height: 46)
        .card(radius: 12)
        .help("A linha tracejada é o limite de sensibilidade. Passou dela, o MacSenses analisa se foi uma batida.")
    }
}

struct TraceCanvas: View {
    let samples: [Double]
    let threshold: Double

    static func y(_ g: Double) -> Double { min(1, max(0, (log10(max(g, 1e-4)) + 3.4) / 3.0)) }

    var body: some View {
        Canvas { ctx, size in
            let h = size.height, w = size.width
            let ty = h - Self.y(threshold) * h
            var dash = Path(); dash.move(to: CGPoint(x: 0, y: ty)); dash.addLine(to: CGPoint(x: w, y: ty))
            ctx.stroke(dash, with: .color(Theme.muted.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            guard samples.count > 1 else { return }
            var line = Path()
            for (i, g) in samples.enumerated() {
                let p = CGPoint(x: Double(i) / Double(samples.count - 1) * w, y: h - Self.y(g) * h)
                if i == 0 { line.move(to: p) } else { line.addLine(to: p) }
            }
            ctx.stroke(line, with: .color(Theme.secondary.opacity(0.7)), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            // O que passou do limite ganha a cor.
            var above = ctx
            above.clip(to: Path(CGRect(x: 0, y: 0, width: w, height: ty)))
            above.stroke(line, with: .color(Theme.accentInk), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .frame(height: 30)
    }
}

// MARK: O Mac visto de cima (modo corpo)

struct DeckView: View {
    let engine: Engine
    var state: AppState { engine.state }

    private let height: CGFloat = 228
    private let padSize = CGSize(width: 236, height: 98)
    private let zoneSize = CGSize(width: 184, height: 98)

    var body: some View {
        let zoneX = contentWidth / 2 - 22 - zoneSize.width / 2
        ZStack {
            Canvas { ctx, size in
                let rows = [14, 14, 13, 11]
                let gap: CGFloat = 6, keyH: CGFloat = 14, side: CGFloat = 40
                for (r, n) in rows.enumerated() {
                    let total = size.width - side * 2
                    let keyW = (total - gap * CGFloat(n - 1)) / CGFloat(n)
                    for i in 0..<n {
                        let rect = CGRect(x: side + CGFloat(i) * (keyW + gap), y: 22 + CGFloat(r) * (keyH + gap), width: keyW, height: keyH)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Theme.well))
                    }
                }
            }
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.well)
                .overlay(Text("trackpad").font(Theme.ui(11)).foregroundStyle(Theme.muted))
                .frame(width: padSize.width, height: padSize.height)
                .offset(y: 54)
            SideZone(engine: engine, side: .left, size: zoneSize).offset(x: -zoneX, y: 54)
            SideZone(engine: engine, side: .right, size: zoneSize).offset(x: zoneX, y: 54)
            ForEach(state.pulses.filter { $0.side != nil }) { p in
                Ripple().offset(x: (p.side == .left ? -1 : 1) * zoneX, y: 54).allowsHitTesting(false)
            }
            if let toast = state.toast {
                ToastView(text: toast.text)
                    .offset(y: -46)
                    .id(toast.id)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
        }
        .frame(width: contentWidth, height: height)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .card()
        .animation(.easeOut(duration: 0.18), value: state.toast?.id)
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.ui(13, .medium)).foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent))
            .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }
}

struct SideZone: View {
    let engine: Engine
    let side: Side
    let size: CGSize
    var state: AppState { engine.state }

    private var active: Bool {
        guard let c = state.calibration else { return false }
        return (c.step == .left && side == .left) || (c.step == .right && side == .right)
    }
    private var count: Int {
        guard let c = state.calibration else { return 0 }
        return side == .left ? c.left.count : c.right.count
    }
    private var flash: Bool { state.pulses.contains { $0.side == side } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack {
            shape.fill(Theme.accent.opacity(flash ? 0.28 : (active ? 0.14 : 0)))
            shape.strokeBorder(active || flash ? Theme.accentInk : Theme.muted.opacity(0.5),
                               style: StrokeStyle(lineWidth: active || flash ? 1.5 : 1, dash: active || flash ? [] : [4, 4]))
            VStack(spacing: 4) {
                if active {
                    Text("\(count) de \(Calibration.needed)").font(Theme.mono(17, .semibold)).foregroundStyle(Theme.accentInk)
                } else {
                    Image(systemName: "hand.tap").font(.system(size: 17)).foregroundStyle(flash ? Theme.accentInk : Theme.muted)
                }
                Text(sideName(side)).font(Theme.ui(12, .medium))
                    .foregroundStyle(active || flash ? Theme.accentInk : Theme.secondary)
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.15), value: flash)
    }
}

/// Uma onda só, curta, saindo de onde a batida foi reconhecida. Sem onda com "reduzir movimento".
struct Ripple: View {
    @State private var go = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Circle()
            .strokeBorder(Theme.accentInk, lineWidth: 2)
            .scaleEffect(go ? 1 : 0.2)
            .opacity(go || reduceMotion ? 0 : 0.8)
            .frame(width: 200, height: 200)
            .onAppear { withAnimation(.easeOut(duration: 0.5)) { go = true } }
    }
}

// MARK: Gestos e ações (modo corpo)

struct SlotsView: View {
    let engine: Engine
    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            SlotColumn(engine: engine, side: .left)
            SlotColumn(engine: engine, side: .right)
        }
        .frame(width: contentWidth)
    }
}

struct SlotColumn: View {
    let engine: Engine
    let side: Side
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(side == .left ? "Lado esquerdo" : "Lado direito").font(Theme.ui(12, .medium)).foregroundStyle(Theme.secondary)
            ForEach(1...3, id: \.self) { n in SlotRow(engine: engine, side: side, count: n) }
        }
    }
}

struct SlotRow: View {
    let engine: Engine
    let side: Side
    let count: Int
    private var key: String { AppState.slotKey(side, count) }
    private var action: Action? { engine.state.slots[key] }

    var body: some View {
        HStack(spacing: 10) {
            Text(tapWords(count))
                .font(Theme.mono(12))
                .foregroundStyle(action == nil ? Theme.muted : Theme.accentInk)
                .frame(width: 92, alignment: .leading)
            Menu {
                ActionMenuItems(engine: engine, key: key)
            } label: {
                ChipLabel(action: action)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .modifier(ChipBackground(filled: action != nil))
        }
        .frame(width: 336)
    }
}

/// Itens do menu de escolha de ação (usado nas linhas do corpo e nas zonas da tela).
struct ActionMenuItems: View {
    let engine: Engine
    let key: String
    private var action: Action? { engine.state.slots[key] }

    var body: some View {
        ForEach(Presets.groups) { group in
            Menu(group.title) {
                ForEach(group.items) { item in
                    Button { engine.setAction(item.action, for: key) } label: {
                        Label(item.title, systemImage: item.symbol)
                    }
                }
            }
        }
        Divider()
        Button("Gravar um atalho…", systemImage: "keyboard") { engine.state.recordingSlot = key }
        Button("Abrir um app…", systemImage: "app.badge") { pickApp() }
        if action != nil {
            Divider()
            Button("Testar agora", systemImage: "play") { engine.test(slot: key) }
            Button("Limpar", systemImage: "xmark", role: .destructive) { engine.setAction(nil, for: key) }
        }
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Escolher"
        if panel.runModal() == .OK, let url = panel.url {
            let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            engine.setAction(.app(path: url.path, name: "Abrir \(name)"), for: key)
        }
    }
}

struct ChipLabel: View {
    let action: Action?
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: action.map(Presets.symbol) ?? "plus")
                .font(.system(size: 13))
                .foregroundStyle(action == nil ? Theme.muted : Theme.secondary)
                .frame(width: 18)
            Text(action?.title ?? "Escolher ação")
                .font(Theme.ui(13))
                .foregroundStyle(action == nil ? Theme.muted : Theme.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .frame(maxWidth: .infinity)
    }
}

struct ChipBackground: ViewModifier {
    let filled: Bool
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(filled ? Theme.surface : Color.clear))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: filled ? [] : [4, 3]))
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }
}

// MARK: Calibragem

struct FirstRunPanel: View {
    let engine: Engine
    var body: some View {
        let body = engine.state.mode == .body
        VStack(spacing: 8) {
            Text(body ? "Primeiro, o MacSenses precisa conhecer as suas batidas" : "Primeiro, o MacSenses precisa conhecer os seus toques na tela")
                .font(Theme.ui(15, .semibold))
            Text(body
                 ? "Cada lugar vibra de um jeito. Você bate 6 vezes de cada lado do trackpad e ele aprende a diferença. Faça na mesa e, se usa no colo, de novo no colo: ele escolhe sozinho qual usar."
                 : "Você toca \(Calibration.neededPerZone) vezes em cada uma das \(engine.state.grid.count) zonas (\(engine.state.grid.count * Calibration.neededPerZone) toques), de leve, com a ponta do dedo. Faça na mesa e, se usa no colo, de novo no colo.")
                .font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center).frame(width: 560)
            HStack(spacing: 8) {
                Button("Calibrar na mesa") { engine.beginCalibration(.desk) }.buttonStyle(PrimaryButton())
                Button("Calibrar no colo") { engine.beginCalibration(.lap) }.buttonStyle(QuietButton())
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CalibrationPanel: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        let cal = state.calibration ?? Calibration()
        VStack(spacing: 8) {
            switch cal.step {
            case .intro:
                EmptyView()
            case .left, .right:
                let side: Side = cal.step == .left ? .left : .right
                Text("Bata \(Calibration.needed) vezes na lateral \(side == .left ? "esquerda" : "direita") do trackpad")
                    .font(Theme.ui(15, .semibold))
                Text("Calibrando \(cal.place.phrase). Com a ponta dos dedos, uma batida de cada vez, sem pressa.")
                    .font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                ProgressDots(done: side == .left ? cal.left.count : cal.right.count, total: Calibration.needed)
                hint(cal.hint)
                cancel
            case .zone:
                Text("Toque no ponto: \(cal.grid.name(cal.zone).lowercased())")
                    .font(Theme.ui(15, .semibold))
                + Text("   zona \(cal.zone + 1) de \(cal.grid.count)").font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                Text("Calibrando \(cal.place.phrase). Toque seco e leve com a ponta do dedo, sempre no ponto. Nunca aperte a tela.")
                    .font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center).frame(width: 560)
                ProgressDots(done: cal.zoneCount, total: Calibration.neededPerZone)
                hint(cal.hint)
                cancel
            case .test where cal.mode == .screen:
                let m = state.zoneModels[AppState.zoneKey(cal.grid, cal.place)]
                let pct = Int(((m?.accuracy ?? 0) * 100).rounded())
                Text(zoneVerdict(pct)).font(Theme.ui(15, .semibold))
                Text(zoneTestText(m, pct))
                    .font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center).frame(width: 580)
                hint(cal.hint)
                doneButtons(cal)
            case .test:
                let m = state.models[cal.place.rawValue]
                let pct = Int(((m?.accuracy ?? 0) * 100).rounded())
                Text(verdict(pct)).font(Theme.ui(15, .semibold))
                Text("Acerto estimado: \(pct)%. Bata à vontade dos dois lados para testar: o lado que o MacSenses entendeu acende.")
                    .font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center).frame(width: 560)
                hint(cal.hint)
                doneButtons(cal)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func hint(_ text: String) -> some View {
        Text(text.isEmpty ? " " : text).font(Theme.ui(12)).foregroundStyle(Theme.accentInk).frame(height: 16)
    }

    private var cancel: some View {
        Button("Cancelar") { engine.cancelCalibration() }.buttonStyle(.plain)
            .font(Theme.ui(12, .medium)).foregroundStyle(Theme.secondary)
    }

    private func doneButtons(_ cal: Calibration) -> some View {
        HStack(spacing: 8) {
            Button("Refazer") { engine.beginCalibration(cal.place) }.buttonStyle(QuietButton())
            Button("Concluir") { engine.finishCalibration() }.buttonStyle(PrimaryButton())
        }
    }

    private func zoneVerdict(_ pct: Int) -> String {
        if pct >= 85 { return "Calibrado. As zonas ficaram bem distintas" }
        if pct >= 65 { return "Dá para usar, mas algumas zonas se confundem" }
        return "As zonas ficaram parecidas. Tente com menos zonas, ou refaça tocando sempre no ponto"
    }

    private func zoneTestText(_ m: ZoneModel?, _ pct: Int) -> String {
        var text = "Acerto estimado: \(pct)%. Toque à vontade na tela: a zona que o MacSenses entendeu acende."
        if let m {
            let weak = m.zoneAccuracy.enumerated().filter { $0.element < 0.7 }.map { m.grid.name($0.offset).lowercased() }
            if !weak.isEmpty { text += " Mais confusas: " + weak.joined(separator: ", ") + "." }
        }
        return text
    }

    private func verdict(_ pct: Int) -> String {
        if pct >= 90 { return "Calibrado. Esquerda e direita ficaram bem distintas" }
        if pct >= 75 { return "Dá para usar, mas pode errar de vez em quando" }
        return "Esquerda e direita ficaram parecidas. Refaça batendo mais perto da lateral"
    }
}

struct ProgressDots: View {
    let done: Int
    let total: Int
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { i in
                let on = i < done
                Circle().fill(on ? Theme.accent : Theme.well)
                    .overlay(Circle().strokeBorder(on ? Theme.accentInk.opacity(0.5) : Theme.hairline))
                    .frame(width: 12, height: 12)
                    .animation(.easeOut(duration: 0.15), value: on)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: Ajustes das batidas

struct SettingsRow: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Sensibilidade").font(Theme.ui(12, .medium)).foregroundStyle(Theme.secondary)
                Slider(value: Binding(get: { state.currentSensitivity }, set: { engine.setSensitivity($0) }), in: 0...1)
                    .frame(width: 220)
                HStack {
                    Text("só batida firme"); Spacer(); Text("qualquer toque")
                }
                .font(Theme.ui(11)).foregroundStyle(Theme.muted).frame(width: 220)
            }
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Som ao disparar", isOn: Binding(get: { state.soundOn }, set: { engine.setSound($0) }))
                Toggle("Ignorar enquanto digito ou clico", isOn: Binding(get: { state.ignoreTyping }, set: { engine.setIgnoreTyping($0) }))
            }
            .toggleStyle(.checkbox)
            .font(Theme.ui(12))
            Spacer()
        }
        .frame(width: contentWidth)
    }
}

// MARK: A tela do Mac, dividida em zonas (modo tela)

struct ScreenDeckView: View {
    let engine: Engine
    var state: AppState { engine.state }

    private let height: CGFloat = 228
    private let lid = CGSize(width: 376, height: 206)

    var body: some View {
        let grid = state.grid
        ZStack {
            VStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.glass)
                    ZoneGridView(engine: engine, grid: grid, size: CGSize(width: lid.width - 16, height: lid.height - 16))
                }
                .frame(width: lid.width, height: lid.height)
                UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6)
                    .fill(Theme.well)
                    .frame(width: lid.width + 64, height: 7)
            }
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(grid.layoutName).font(Theme.mono(26, .medium))
                    Text("\(grid.count) zonas").font(Theme.ui(12)).foregroundStyle(Theme.secondary)
                    Text("Clique numa zona\npara escolher a ação").font(Theme.ui(11)).foregroundStyle(Theme.muted)
                        .padding(.top, 8)
                }
                Spacer()
                if let toast = state.toast {
                    Text(toast.text)
                        .font(Theme.ui(12, .medium)).foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .frame(maxWidth: 140, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent))
                        .id(toast.id)
                        .transition(.opacity.combined(with: .offset(y: 4)))
                } else {
                    Text("Toque leve,\ncom a ponta\ndo dedo").font(Theme.ui(11)).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.trailing)
                }
            }
            .padding(.horizontal, 26)
        }
        .frame(width: contentWidth, height: height)
        .card()
        .animation(.easeOut(duration: 0.18), value: state.toast?.id)
    }
}

struct ZoneGridView: View {
    let engine: Engine
    let grid: ZoneGrid
    let size: CGSize
    private let gap: CGFloat = 6

    var body: some View {
        let cw = (size.width - gap * CGFloat(grid.columns - 1)) / CGFloat(grid.columns)
        let ch = (size.height - gap * CGFloat(grid.rows - 1)) / CGFloat(grid.rows)
        VStack(spacing: gap) {
            ForEach(0..<grid.rows, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(0..<grid.columns, id: \.self) { c in
                        ZoneCell(engine: engine, grid: grid, zone: r * grid.columns + c, size: CGSize(width: cw, height: ch))
                    }
                }
            }
        }
    }
}

struct ZoneCell: View {
    let engine: Engine
    let grid: ZoneGrid
    let zone: Int
    let size: CGSize
    var state: AppState { engine.state }

    private var key: String { grid.slotKey(zone) }
    private var action: Action? { state.slots[key] }
    private var calibrating: Bool { state.calibration?.mode == .screen && state.calibration?.step == .zone }
    private var active: Bool { calibrating && state.calibration?.zone == zone }
    private var done: Bool { calibrating && (state.calibration?.zone ?? 0) > zone }
    private var flash: Bool { state.pulses.contains { $0.zone == zone } }
    private var compact: Bool { grid == .nine }

    var body: some View {
        Menu {
            ActionMenuItems(engine: engine, key: key)
        } label: {
            cell
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .disabled(calibrating)
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.15), value: flash)
    }

    private var cell: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let lit = flash || active
        return ZStack {
            shape.fill(lit ? Theme.glassAccent.opacity(flash ? 0.30 : 0.14) : Theme.glassCell.opacity(action == nil ? 0.55 : 1))
            shape.strokeBorder(lit ? Theme.glassAccent : (action == nil ? Theme.glassLine : Color.clear),
                               style: StrokeStyle(lineWidth: lit ? 1.5 : 1, dash: action == nil && !lit ? [4, 3] : []))
            if active {
                VStack(spacing: 4) {
                    Circle().fill(Theme.glassAccent).frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(Theme.glassAccent.opacity(0.35), lineWidth: 4).frame(width: 20, height: 20))
                    Text("\(state.calibration?.zoneCount ?? 0) de \(Calibration.neededPerZone)")
                        .font(Theme.mono(compact ? 10 : 12, .medium)).foregroundStyle(Theme.glassAccent)
                }
            } else if calibrating {
                Image(systemName: done ? "checkmark" : "circle.dotted").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(done ? Theme.glassAccent : Theme.glassMuted.opacity(0.6))
            } else {
                VStack(spacing: compact ? 2 : 4) {
                    Text(grid.name(zone)).font(Theme.ui(compact ? 9.5 : 10.5))
                        .foregroundStyle(flash ? Theme.glassAccent : Theme.glassMuted).lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 4) {
                        Image(systemName: action.map(Presets.symbol) ?? "plus")
                            .font(.system(size: compact ? 10 : 11))
                            .foregroundStyle(action == nil ? Theme.glassMuted : Theme.glassAccent)
                        if action != nil || !compact {
                            Text(action?.title ?? "Escolher").font(Theme.ui(compact ? 10.5 : 12, .medium))
                                .foregroundStyle(action == nil ? Theme.glassMuted : Theme.glassInk).lineLimit(1).minimumScaleFactor(0.75)
                        }
                    }
                }
                .padding(.horizontal, 6)
            }
        }
        .contentShape(shape)
    }
}

/// Painel do modo tela depois de calibrar: dicas, acerto de cada perfil e aviso de ângulo da tampa.
struct ScreenInfoPanel: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        VStack(spacing: 6) {
            Text("Toque na tela e a zona acende").font(Theme.ui(15, .semibold))
            Text("Toque de leve, com a ponta do dedo, perto do meio da zona, e espere meio segundo entre um toque e outro. Nunca aperte a tela.")
                .font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center).frame(width: 580)
            ForEach(Place.allCases, id: \.self) { place in
                if let m = state.zoneModel(place) {
                    Text(line(place, m)).font(Theme.ui(12, .medium))
                        .foregroundStyle(m.accuracy >= 0.85 ? Theme.good : Theme.accentInk)
                        .multilineTextAlignment(.center).lineLimit(2).frame(width: 620)
                }
            }
            if let warn = angleWarning {
                Text(warn).font(Theme.ui(12)).foregroundStyle(Theme.accentInk).multilineTextAlignment(.center).frame(width: 620)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func line(_ place: Place, _ m: ZoneModel) -> String {
        let weak = m.zoneAccuracy.enumerated().filter { $0.element < 0.7 }.map { state.grid.name($0.offset).lowercased() }
        return "\(place.title.capitalized): acerto estimado \(Int((m.accuracy * 100).rounded()))%"
            + (weak.isEmpty ? "" : " · mais confusas: " + weak.joined(separator: ", "))
    }

    /// O sensor da dobradiça diz se a tampa está bem diferente de quando calibrou.
    private var angleWarning: String? {
        guard let now = state.lidAngle,
              let cal = state.currentZoneModels.compactMap(\.lidAngle).first,
              abs(now - cal) >= 15 else { return nil }
        return "A tampa está a \(Int(now))°, e você calibrou com \(Int(cal))°. Se errar muito, calibre de novo nesse ângulo."
    }
}

// MARK: - Aba Bordas do trackpad

struct EdgesTab: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Toggle("Usar as bordas do trackpad", isOn: Binding(get: { state.edgesEnabled }, set: { engine.setEdgesEnabled($0) }))
                    .toggleStyle(.switch).tint(Theme.accent).font(Theme.ui(13, .medium))
                Spacer()
                Toggle("Segurar o cursor enquanto desliza", isOn: Binding(get: { state.edgeHoldCursor }, set: { engine.setEdgeHoldCursor($0) }))
                    .toggleStyle(.checkbox).font(Theme.ui(12))
                    .disabled(!state.edgesEnabled)
            }
            EdgeStage(engine: engine)
                .opacity(state.edgesEnabled ? 1 : 0.5)
                .disabled(!state.edgesEnabled)
            Text("Deslize um dedo rente à borda: nas laterais, para cima e para baixo; em cima e embaixo, para os lados. Tocar, clicar e mover o cursor perto da borda continua normal, só conta o dedo que desliza ao longo dela.")
                .font(Theme.ui(13)).foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center).frame(width: 600)
                .fixedSize(horizontal: false, vertical: true)
            Text(liveLine).font(Theme.mono(12)).foregroundStyle(state.activeEdge == nil ? Theme.muted : Theme.accentInk)
        }
        .frame(width: contentWidth)
    }

    private var liveLine: String {
        if !state.trackpadAvailable { return "Não consegui ler o trackpad deste Mac" }
        if !state.edgesEnabled { return "Bordas desligadas" }
        if let e = state.activeEdge { return "\(e.title): \(state.lastEdgeStep.isEmpty ? state.edgeAction(e).title : state.lastEdgeStep)" }
        let n = state.liveTouches.count
        return n == 0 ? "Nenhum dedo no trackpad" : (n == 1 ? "1 dedo no trackpad" : "\(n) dedos no trackpad")
    }
}

struct EdgeStage: View {
    let engine: Engine
    var state: AppState { engine.state }
    private let pad = CGSize(width: 344, height: 215)
    private let menuSize = CGSize(width: 150, height: 44)

    var body: some View {
        let sideX = pad.width / 2 + 16 + menuSize.width / 2
        let topY = pad.height / 2 + 12 + menuSize.height / 2
        ZStack {
            TrackpadDrawing(engine: engine, size: pad)
            EdgeMenu(engine: engine, edge: .left).offset(x: -sideX)
            EdgeMenu(engine: engine, edge: .right).offset(x: sideX)
            EdgeMenu(engine: engine, edge: .top).offset(y: -topY)
            EdgeMenu(engine: engine, edge: .bottom).offset(y: topY)
        }
        .frame(width: contentWidth, height: pad.height + 2 * (menuSize.height + 12) + 28)
        .card()
    }
}

/// O trackpad grande, com as quatro faixas das bordas e os dedos ao vivo.
struct TrackpadDrawing: View {
    let engine: Engine
    let size: CGSize
    var state: AppState { engine.state }

    var body: some View {
        let band = CGFloat(engine.slider.band)
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.well)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.hairline))
            ForEach(TrackpadEdge.allCases, id: \.self) { e in
                bandShape(e, band: band)
            }
            ForEach(Array(state.liveTouches.enumerated()), id: \.offset) { _, t in
                Circle()
                    .fill(state.activeEdge != nil ? Theme.accent : Theme.ink.opacity(0.22))
                    .overlay(Circle().strokeBorder(state.activeEdge != nil ? Theme.accentInk : Theme.ink.opacity(0.3), lineWidth: 1))
                    .frame(width: 24, height: 24)
                    .position(x: CGFloat(t.x) * size.width, y: CGFloat(1 - t.y) * size.height)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .animation(.easeOut(duration: 0.12), value: state.activeEdge)
    }

    @ViewBuilder
    private func bandShape(_ e: TrackpadEdge, band: CGFloat) -> some View {
        let on = state.edgeAction(e) != .off
        let live = state.activeEdge == e
        let thick = (e.isVertical ? size.width : size.height) * band
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            shape.fill(Theme.accent.opacity(live ? 0.55 : (on ? 0.22 : 0)))
            shape.strokeBorder(on ? Theme.accentInk.opacity(live ? 1 : 0.55) : Theme.muted.opacity(0.35),
                               style: StrokeStyle(lineWidth: 1, dash: on ? [] : [3, 3]))
            Image(systemName: e.isVertical ? "arrow.up.and.down" : "arrow.left.and.right")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(on ? Theme.accentInk : Theme.muted.opacity(0.6))
        }
        .frame(width: e.isVertical ? thick : size.width - 2 * size.width * band - 12,
               height: e.isVertical ? size.height - 2 * size.height * band - 12 : thick)
        .position(position(e, thick: thick))
    }

    private func position(_ e: TrackpadEdge, thick: CGFloat) -> CGPoint {
        let inset: CGFloat = 4
        switch e {
        case .left: return CGPoint(x: inset + thick / 2, y: size.height / 2)
        case .right: return CGPoint(x: size.width - inset - thick / 2, y: size.height / 2)
        case .top: return CGPoint(x: size.width / 2, y: inset + thick / 2)
        case .bottom: return CGPoint(x: size.width / 2, y: size.height - inset - thick / 2)
        }
    }
}

struct EdgeMenu: View {
    let engine: Engine
    let edge: TrackpadEdge
    var state: AppState { engine.state }

    var body: some View {
        let action = state.edgeAction(edge)
        Menu {
            Picker(edge.title, selection: Binding(get: { state.edgeAction(edge) }, set: { engine.setEdgeAction($0, for: edge) })) {
                ForEach(EdgeAction.allCases) { a in Label(a.title, systemImage: a.symbol).tag(a) }
            }
            .pickerStyle(.inline)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(edge.shortTitle)
                    Image(systemName: edge.isVertical ? "arrow.up.and.down" : "arrow.left.and.right").font(.system(size: 9))
                }
                .font(Theme.ui(11)).foregroundStyle(Theme.secondary)
                HStack(spacing: 6) {
                    Image(systemName: action.symbol).font(.system(size: 11)).foregroundStyle(action == .off ? Theme.muted : Theme.accentInk)
                    Text(action.title).font(Theme.ui(12.5, .medium)).foregroundStyle(action == .off ? Theme.muted : Theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .medium)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: 150, height: 44)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .modifier(ChipBackground(filled: action != .off))
        .frame(width: 150, height: 44)
    }
}

// MARK: - Aba Sensores

struct SensorsTab: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        VStack(spacing: 12) {
            SensorMap(engine: engine)
            VStack(spacing: 0) {
                SensorRow(number: 1, name: "Acelerômetro e giroscópio",
                          place: "Um chip na placa-mãe, embaixo do teclado. A Apple não divulga o ponto exato.",
                          use: "Sente as batidas no corpo e na tela",
                          reading: accelReading, detail: gyroReading)
                Divider().overlay(Theme.hairline)
                SensorRow(number: 2, name: "Ângulo da tampa", place: "Na dobradiça.",
                          use: "Avisa se a tampa está num ângulo diferente da calibragem da tela",
                          reading: state.lidAngle.map { "\(Int($0))°" } ?? "sem leitura", detail: nil)
                Divider().overlay(Theme.hairline)
                SensorRow(number: 3, name: "Trackpad", place: "O próprio trackpad, que sente cada dedo.",
                          use: "Lê os deslizes nas bordas",
                          reading: touchReading, detail: nil)
            }
            .padding(.horizontal, 16)
            .card(radius: 12)
            Text("Tudo é lido e fica neste Mac. Nenhum desses sensores tem leitura oficial da Apple para apps, então uma atualização do macOS pode mudar algo.")
                .font(Theme.ui(11)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).frame(width: 600)
        }
        .frame(width: contentWidth)
        .task(id: state.windowVisible) {
            while !Task.isCancelled && state.windowVisible {
                engine.sampleLive()
                try? await Task.sleep(for: .milliseconds(120))
            }
        }
    }

    private var accelReading: String {
        guard let a = state.liveAccel else { return state.sensorAvailable ? "sensor parado" : "sem sensor" }
        return "x \(reading(a.x))  y \(reading(a.y))  z \(reading(a.z)) g"
    }
    private var gyroReading: String? {
        guard let g = state.liveGyro else { return nil }
        return "giro \(reading(g.norm, digits: 1, signed: false)) °/s"
    }
    private var touchReading: String {
        if !state.trackpadAvailable { return "sem leitura" }
        if !state.edgesEnabled { return "desligado" }
        let n = state.liveTouches.count
        return n == 0 ? "nenhum dedo" : (n == 1 ? "1 dedo" : "\(n) dedos")
    }
}

struct SensorRow: View {
    let number: Int
    let name: String
    let place: String
    let use: String
    let reading: String
    let detail: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NumberBadge(number: number).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Theme.ui(13, .semibold))
                Text(place + " " + use + ".").font(Theme.ui(12)).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(reading).font(Theme.mono(12)).monospacedDigit()
                if let detail { Text(detail).font(Theme.mono(11)).foregroundStyle(Theme.secondary) }
            }
            .frame(width: 230, alignment: .trailing)
        }
        .padding(.vertical, 10)
    }
}

struct NumberBadge: View {
    let number: Int
    var body: some View {
        Text("\(number)").font(Theme.ui(11, .semibold)).foregroundStyle(Theme.onAccent)
            .frame(width: 20, height: 20)
            .background(Circle().fill(Theme.accent))
    }
}

/// O MacBook visto de cima, com onde fica cada sensor, e a tampa vista de lado com o ângulo ao vivo.
struct SensorMap: View {
    let engine: Engine
    var state: AppState { engine.state }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let base = CGSize(width: 400, height: 238)

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                macTop
                // 1: placa-mãe (região, não ponto exato)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.accentInk.opacity(0.8), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.accent.opacity(0.10)))
                    .frame(width: 196, height: 64)
                    .overlay(alignment: .bottomTrailing) {
                        Text("placa-mãe").font(Theme.ui(10)).foregroundStyle(Theme.accentInk).padding(6)
                    }
                    .offset(x: (base.width - 196) / 2, y: 34)
                marker(1).offset(x: base.width / 2 - 10, y: 56)
                    .keyframeAnimator(initialValue: 1.0, trigger: state.lastHitAt) { v, s in v.scaleEffect(s) } keyframes: { _ in
                        KeyframeTrack { CubicKeyframe(reduceMotion ? 1 : 1.35, duration: 0.08); CubicKeyframe(1, duration: 0.3) }
                    }
                // 2: dobradiça
                marker(2).offset(x: base.width / 2 - 10, y: -10)
                // 3: trackpad, com os dedos ao vivo
                marker(3).offset(x: base.width / 2 - 10, y: 182)
            }
            .frame(width: base.width, height: base.height)
            .padding(.leading, 40)
            Spacer()
            LidGauge(angle: state.lidAngle)
                .frame(width: 180, height: 170)
                .padding(.trailing, 36)
        }
        .frame(width: contentWidth, height: 272)
        .card()
    }

    private var macTop: some View {
        ZStack(alignment: .topLeading) {
            // Dobradiça
            UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6)
                .fill(Theme.well).frame(width: base.width - 40, height: 8).offset(x: 20, y: 0)
            // Base
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.raised)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.hairline))
                .frame(width: base.width, height: base.height - 8).offset(y: 8)
            Canvas { ctx, size in
                let rows = [14, 14, 13, 11]
                let gap: CGFloat = 4, keyH: CGFloat = 11, side: CGFloat = 26
                for (r, n) in rows.enumerated() {
                    let total = size.width - side * 2
                    let keyW = (total - gap * CGFloat(n - 1)) / CGFloat(n)
                    for i in 0..<n {
                        let rect = CGRect(x: side + CGFloat(i) * (keyW + gap), y: 26 + CGFloat(r) * (keyH + gap), width: keyW, height: keyH)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(Theme.well))
                    }
                }
            }
            .frame(width: base.width, height: base.height)
            // Trackpad
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.well)
                ForEach(Array(state.liveTouches.enumerated()), id: \.offset) { _, t in
                    Circle().fill(Theme.accent).frame(width: 12, height: 12)
                        .position(x: CGFloat(t.x) * 170, y: CGFloat(1 - t.y) * 96)
                }
            }
            .frame(width: 170, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .offset(x: (base.width - 170) / 2, y: 130)
        }
    }

    private func marker(_ n: Int) -> some View {
        NumberBadge(number: n)
            .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 2))
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
    }
}

/// A tampa vista de lado, no ângulo que o sensor da dobradiça mede agora.
struct LidGauge: View {
    let angle: Double?

    var body: some View {
        let a = min(max(angle ?? 110, 0), 180)
        VStack(spacing: 6) {
            Canvas { ctx, size in
                let hinge = CGPoint(x: size.width * 0.42, y: size.height * 0.86)
                let baseLen = size.width * 0.5, lidLen = size.height * 0.78
                // Base (vai para a direita, apoiada)
                var b = Path(); b.move(to: hinge); b.addLine(to: CGPoint(x: hinge.x + baseLen, y: hinge.y))
                ctx.stroke(b, with: .color(Theme.secondary), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                // Arco do ângulo (da base até a tampa)
                let rad = a * .pi / 180
                var arc = Path()
                for i in 0...24 {
                    let t = rad * Double(i) / 24
                    let p = CGPoint(x: hinge.x + cos(t) * 30, y: hinge.y - sin(t) * 30)
                    if i == 0 { arc.move(to: p) } else { arc.addLine(to: p) }
                }
                ctx.stroke(arc, with: .color(Theme.accentInk.opacity(0.7)), style: StrokeStyle(lineWidth: 1.2, dash: [2, 3]))
                // Tampa
                let lidTip = CGPoint(x: hinge.x + cos(rad) * lidLen, y: hinge.y - sin(rad) * lidLen)
                var l = Path(); l.move(to: hinge); l.addLine(to: lidTip)
                ctx.stroke(l, with: .color(angle == nil ? Theme.muted : Theme.ink), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: hinge.x - 4, y: hinge.y - 4, width: 8, height: 8)), with: .color(Theme.accent))
            }
            .frame(height: 130)
            Text(angle.map { "\(Int($0))°" } ?? "sem leitura").font(Theme.mono(20, .medium)).monospacedDigit()
            Text("tampa aberta").font(Theme.ui(11)).foregroundStyle(Theme.secondary)
        }
        .animation(.easeOut(duration: 0.25), value: angle)
    }
}

// MARK: - Rodapé

struct FooterBar: View {
    let engine: Engine
    var state: AppState { engine.state }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 12) {
                Text(state.lastDetail.isEmpty ? "Pronto" : state.lastDetail)
                    .font(Theme.mono(11)).foregroundStyle(Theme.muted).lineLimit(1).truncationMode(.tail)
                    .layoutPriority(1)
                    .help(state.lastMeasures)
                Spacer(minLength: 0)
                if state.ignoreTyping && !state.typingGuardActive {
                    Button { engine.requestInputMonitoring() } label: {
                        // Versão curta quando a última batida ocupa mais espaço.
                        ViewThatFits(in: .horizontal) {
                            Text("Libere “Monitoramento de Entrada” para ignorar digitação e cliques").underline()
                            Text("Libere “Monitoramento de Entrada”").underline()
                        }
                        .font(Theme.ui(11)).foregroundStyle(Theme.secondary).lineLimit(1)
                        .frame(maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Para ignorar digitação e cliques. Abre o Monitoramento de Entrada nos Ajustes do Sistema")
                }
                AuthorSignature()
            }
            .frame(height: 36)
        }
        .frame(width: contentWidth)
        .padding(.bottom, 4)
    }
}

/// Assinatura "MacSenses · by rafabittt", com link para o perfil do desenvolvedor no GitHub.
struct AuthorSignature: View {
    var body: some View {
        Link(destination: Developer.profile) {
            Text("MacSenses · by **rafabittt**")
                .font(Theme.ui(11)).foregroundStyle(Theme.muted)
                .lineLimit(1).fixedSize()
        }
        .buttonStyle(.plain)
        .help("github.com/rafabittt")
        .accessibilityHint(Text("Abre o perfil do desenvolvedor no GitHub"))
    }
}

// MARK: - Gravar atalho

struct RecorderSheet: View {
    let engine: Engine
    let slot: String
    @State private var captured: (code: UInt16, flags: UInt64, label: String)?

    var body: some View {
        VStack(spacing: 16) {
            Text("Aperte o atalho que o MacSenses deve fazer").font(Theme.ui(15, .semibold))
            Text(captured?.label ?? "…")
                .font(Theme.mono(30, .medium)).foregroundStyle(captured == nil ? Theme.muted : Theme.ink)
                .frame(width: 280, height: 72)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.well))
            KeyCatcher { code, mods, chars in
                captured = (code, ShortcutRunner.cgFlags(mods), ShortcutRunner.label(code: code, flags: mods, characters: chars))
            }
            .frame(width: 1, height: 1)
            HStack(spacing: 8) {
                Button("Cancelar") { engine.state.recordingSlot = nil }.buttonStyle(QuietButton())
                Button("Usar este atalho") {
                    if let c = captured { engine.setAction(.keys(code: c.code, flags: c.flags, label: c.label), for: slot) }
                    engine.state.recordingSlot = nil
                }
                .buttonStyle(PrimaryButton()).disabled(captured == nil).opacity(captured == nil ? 0.5 : 1)
            }
        }
        .padding(28)
        .frame(width: 400)
        .background(Theme.bg)
        .foregroundStyle(Theme.ink)
    }
}

struct KeyCatcher: NSViewRepresentable {
    let onKey: (UInt16, NSEvent.ModifierFlags, String?) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let v = CatcherView(); v.onKey = onKey; return v
    }
    func updateNSView(_ nsView: CatcherView, context: Context) { nsView.onKey = onKey }

    final class CatcherView: NSView {
        var onKey: ((UInt16, NSEvent.ModifierFlags, String?) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(self) }
        }
        override func keyDown(with event: NSEvent) { report(event) }
        override func performKeyEquivalent(with event: NSEvent) -> Bool { report(event); return true }
        private func report(_ e: NSEvent) {
            let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
            onKey?(e.keyCode, mods, e.charactersIgnoringModifiers)
        }
    }
}
