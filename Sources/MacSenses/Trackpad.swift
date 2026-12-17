import AppKit
import CoreGraphics
import Foundation
import MacSensesCore

/// Lê os dedos no trackpad (posição de cada um, ~100 vezes por segundo enquanto há toque).
///
/// Usa o `MultitouchSupport`, framework interno do macOS (o mesmo que apps de gestos usam há anos),
/// carregado em tempo de execução: sem ele, o app continua funcionando, só sem as bordas.
/// Não precisa de permissão para ler; só lê posições, nunca o que você digita.
final class TrackpadReader {
    /// Dedos encostados no quadro atual. Chamado na thread principal.
    var onFrame: (([TouchPoint]) -> Void)?
    private(set) var isRunning = false

    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias DeviceFn = @convention(c) (UnsafeMutableRawPointer) -> Void
    private typealias StartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void
    private typealias IsBuiltIn = @convention(c) (UnsafeMutableRawPointer) -> Bool
    typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer, Callback) -> Void

    private struct API {
        let createList: CreateList, register: RegisterFn, unregister: RegisterFn
        let start: StartFn, stop: DeviceFn, isBuiltIn: IsBuiltIn?
    }

    private static let api: API? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let a = dlsym(h, "MTDeviceCreateList"), let b = dlsym(h, "MTRegisterContactFrameCallback"),
              let c = dlsym(h, "MTUnregisterContactFrameCallback"), let d = dlsym(h, "MTDeviceStart"),
              let e = dlsym(h, "MTDeviceStop") else { return nil }
        return API(createList: unsafeBitCast(a, to: CreateList.self), register: unsafeBitCast(b, to: RegisterFn.self),
                   unregister: unsafeBitCast(c, to: RegisterFn.self), start: unsafeBitCast(d, to: StartFn.self),
                   stop: unsafeBitCast(e, to: DeviceFn.self),
                   isBuiltIn: dlsym(h, "MTDeviceIsBuiltIn").map { unsafeBitCast($0, to: IsBuiltIn.self) })
    }()

    static var isAvailable: Bool { api != nil }

    private var devices: [AnyObject] = []

    @discardableResult
    func start() -> Bool {
        guard !isRunning, let api = Self.api else { return isRunning }
        let all = (api.createList()?.takeRetainedValue() as? [AnyObject]) ?? []
        // O trackpad do próprio Mac; se não achar, usa o que houver (Magic Trackpad).
        let builtIn = all.filter { api.isBuiltIn?(Unmanaged.passUnretained($0).toOpaque()) ?? false }
        devices = builtIn.isEmpty ? Array(all.prefix(1)) : builtIn
        guard !devices.isEmpty else { return false }
        trackpadSink = { [weak self] touches in self?.onFrame?(touches) }
        for d in devices {
            let ptr = Unmanaged.passUnretained(d).toOpaque()
            api.register(ptr, contactCallback)
            api.start(ptr, 0)
        }
        isRunning = true
        return true
    }

    func stop() {
        guard isRunning, let api = Self.api else { return }
        for d in devices {
            let ptr = Unmanaged.passUnretained(d).toOpaque()
            api.unregister(ptr, contactCallback)
            api.stop(ptr)
        }
        devices = []
        isRunning = false
        trackpadSink = nil
    }
}

private var trackpadSink: (([TouchPoint]) -> Void)?

/// Formato de cada dedo no MultitouchSupport: 96 bytes. Campos usados: id (16), estado (20),
/// posição normalizada x/y (32/36). Estados 3 e 4 = encostando / encostado.
private let contactCallback: TrackpadReader.Callback = { _, data, count, _, _ in
    var touches: [TouchPoint] = []
    if let data, count > 0 {
        for i in 0..<Int(count) {
            let base = data + i * 96
            let state = base.loadUnaligned(fromByteOffset: 20, as: Int32.self)
            guard state == 3 || state == 4 else { continue }
            let id = Int(base.loadUnaligned(fromByteOffset: 16, as: Int32.self))
            let x = Double(base.loadUnaligned(fromByteOffset: 32, as: Float.self))
            let y = Double(base.loadUnaligned(fromByteOffset: 36, as: Float.self))
            touches.append(TouchPoint(id: id, x: min(max(x, 0), 1), y: min(max(y, 0), 1)))
        }
    }
    DispatchQueue.main.async { trackpadSink?(touches) }
    return 0
}

/// Segura o cursor parado enquanto o dedo desliza numa borda (senão a seta anda junto com o volume).
/// É um "event tap" ativo: precisa da permissão de Acessibilidade, a mesma dos atalhos. Fica desligado
/// e só liga durante o deslize, para nunca atrasar o mouse no uso normal.
final class PointerHold {
    var holding = false {
        didSet {
            if holding { since = Date() }
            if let tap, holding != oldValue { CGEvent.tapEnable(tap: tap, enable: holding) }
        }
    }
    private var since = Date()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isRunning: Bool { tap != nil }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: holdCallback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: holding)
        return true
    }

    func stop() {
        holding = false
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil; source = nil
    }

    fileprivate func shouldSwallow() -> Bool {
        // Trava de segurança: nunca segura o cursor por mais de 8 s seguidos.
        if holding, Date().timeIntervalSince(since) > 8 { DispatchQueue.main.async { self.holding = false }; return false }
        return holding
    }

    fileprivate func reenable() { if let tap, holding { CGEvent.tapEnable(tap: tap, enable: true) } }
}

private func holdCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                          refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let hold = Unmanaged<PointerHold>.fromOpaque(refcon).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        hold.reenable()
        return Unmanaged.passUnretained(event)
    }
    return hold.shouldSwallow() ? nil : Unmanaged.passUnretained(event)
}

/// O que cada borda do trackpad controla.
enum EdgeAction: String, Codable, CaseIterable, Identifiable {
    case off, brightness, volume, keyboardLight, tracks, spaces, zoom, tabs
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Nada"
        case .brightness: return "Brilho da tela"
        case .volume: return "Volume"
        case .keyboardLight: return "Luz do teclado"
        case .tracks: return "Faixas da música"
        case .spaces: return "Mesas (Spaces)"
        case .zoom: return "Zoom do app"
        case .tabs: return "Abas"
        }
    }

    var symbol: String {
        switch self {
        case .off: return "minus"
        case .brightness: return "sun.max"
        case .volume: return "speaker.wave.2"
        case .keyboardLight: return "light.max"
        case .tracks: return "forward.end"
        case .spaces: return "rectangle.split.3x1"
        case .zoom: return "plus.magnifyingglass"
        case .tabs: return "square.on.square"
        }
    }

    /// Quanto o dedo anda (fração do trackpad) por passo. Brilho e volume em passos curtos (16 no
    /// comprimento todo); trocar de faixa ou de mesa pede um deslize mais longo.
    var stepSize: Double {
        switch self {
        case .off: return 1
        case .brightness, .volume, .keyboardLight: return 0.055
        case .zoom: return 0.14
        case .tabs: return 0.18
        case .tracks, .spaces: return 0.3
        }
    }

    /// Ação para +1 (para cima / para a direita) e para -1.
    var actions: (up: Action, down: Action)? {
        switch self {
        case .off: return nil
        case .brightness: return (.media(.brightnessUp, label: "Brilho +"), .media(.brightnessDown, label: "Brilho −"))
        case .volume: return (.media(.volumeUp, label: "Volume +"), .media(.volumeDown, label: "Volume −"))
        case .keyboardLight: return (.media(.keyboardLightUp, label: "Luz do teclado +"), .media(.keyboardLightDown, label: "Luz do teclado −"))
        case .tracks: return (.media(.next, label: "Próxima faixa"), .media(.previous, label: "Faixa anterior"))
        case .spaces: return (.keys(code: 124, flags: Mod.ctrl, label: "Mesa à direita"), .keys(code: 123, flags: Mod.ctrl, label: "Mesa à esquerda"))
        case .zoom: return (.keys(code: 24, flags: Mod.cmd, label: "Aumentar"), .keys(code: 27, flags: Mod.cmd, label: "Diminuir"))
        case .tabs: return (.keys(code: 48, flags: Mod.ctrl, label: "Aba seguinte"), .keys(code: 48, flags: Mod.ctrl | Mod.shift, label: "Aba anterior"))
        }
    }
}

extension TrackpadEdge {
    var title: String {
        switch self {
        case .left: return "Borda esquerda"
        case .right: return "Borda direita"
        case .top: return "Borda de cima"
        case .bottom: return "Borda de baixo"
        }
    }
    var shortTitle: String {
        switch self {
        case .left: return "Esquerda"
        case .right: return "Direita"
        case .top: return "Em cima"
        case .bottom: return "Embaixo"
        }
    }
    /// Como deslizar nessa borda.
    var motion: String { isVertical ? "sobe e desce" : "para os lados" }
}
