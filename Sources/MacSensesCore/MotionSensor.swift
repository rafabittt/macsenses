import Foundation
import IOKit
import IOKit.hid

/// Lê o acelerômetro e o giroscópio embutidos nos Macs com Apple Silicon (MacBooks).
///
/// Os sensores ficam atrás do driver `AppleSPUHIDDriver` (página HID 0xFF00, usos 3 e 9) e **não têm
/// API pública**: este código usa o que o próprio IOKit expõe. Funciona sem sudo, mas não é
/// documentado pela Apple e pode mudar em versões futuras do macOS. Chega ~800 leituras por segundo.
public final class MotionSensor {
    public typealias Handler = (_ time: Double, _ value: Vec3) -> Void

    /// Aceleração em g (gravidade ≈ 1). Chamado na thread do sensor.
    public var onAccel: Handler?
    /// Velocidade angular em graus/s. Chamado na thread do sensor.
    public var onGyro: Handler?

    public private(set) var isRunning = false
    /// Instante (relógio de `now()`) da última leitura que chegou. Serve para saber se o fluxo parou
    /// (por exemplo, depois de o Mac dormir). Escrito na thread do sensor.
    public private(set) var lastSampleTime: Double = 0
    /// Última aceleração (g, com gravidade) e giro (graus/s) lidos, para mostrar ao vivo.
    public private(set) var latestAccel = Vec3.zero
    public private(set) var latestGyro = Vec3.zero

    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var channels: [Channel] = []
    private var buffers: [UnsafeMutablePointer<UInt8>] = []

    public init() {}

    // MARK: Tempo

    private static let tickToSeconds: Double = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom) / 1_000_000_000
    }()

    /// "Agora" no mesmo relógio dos carimbos das leituras (segundos desde o boot, sem contar sleep).
    public static func now() -> Double { Double(mach_absolute_time()) * tickToSeconds }

    // MARK: Disponibilidade

    /// Este Mac tem o acelerômetro? (MacBooks com Apple Silicon sim; desktops e Intel não.)
    public static var isAvailable: Bool {
        var found = false
        forEachDriver { name, _ in if name == "accel" { found = true } }
        return found
    }

    private static func forEachDriver(_ body: (String, io_service_t) -> Void) {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleSPUHIDDriver"), &it) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(it) }
        var svc = IOIteratorNext(it)
        while svc != 0 {
            let name = IORegistryEntryCreateCFProperty(svc, "Product" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String ?? ""
            body(name, svc)
            IOObjectRelease(svc)
            svc = IOIteratorNext(it)
        }
    }

    /// Liga o fluxo de dados dos sensores (por padrão eles ficam parados).
    private static func power(_ on: Bool) {
        forEachDriver { name, svc in
            guard name == "accel" || name == "gyro" else { return }
            let props: [(String, Int)] = on
                ? [("SensorPropertyReportingState", 1), ("SensorPropertyPowerState", 1), ("ReportInterval", 1000)]
                : [("SensorPropertyReportingState", 0), ("SensorPropertyPowerState", 0), ("ReportInterval", 0)]
            for (key, value) in props {
                IORegistryEntrySetCFProperty(svc, key as CFString, value as CFNumber)
            }
        }
    }

    // MARK: Ciclo de vida

    fileprivate final class Channel {
        enum Kind { case accel, gyro }
        let kind: Kind
        unowned let sensor: MotionSensor
        init(kind: Kind, sensor: MotionSensor) { self.kind = kind; self.sensor = sensor }
    }

    @discardableResult
    public func start() -> Bool {
        if isRunning { return true }
        guard Self.isAvailable else { return false }
        Self.power(true)

        final class Box { var ok = false }
        let box = Box()
        let ready = DispatchSemaphore(value: 0)

        let th = Thread { [unowned self] in
            let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
            IOHIDManagerSetDeviceMatchingMultiple(manager, [
                [kIOHIDPrimaryUsagePageKey: 0xFF00, kIOHIDPrimaryUsageKey: 3],
                [kIOHIDPrimaryUsagePageKey: 0xFF00, kIOHIDPrimaryUsageKey: 9],
            ] as CFArray)
            IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            guard IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
                ready.signal(); return
            }
            let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
            for device in devices {
                let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? ""
                let kind: Channel.Kind
                switch product {
                case "accel": kind = .accel
                case "gyro": kind = .gyro
                default: continue   // o teclado/trackpad interno aparece com o mesmo uso: ignorar
                }
                let channel = Channel(kind: kind, sensor: self)
                let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
                self.channels.append(channel)
                self.buffers.append(buffer)
                IOHIDDeviceRegisterInputReportWithTimeStampCallback(
                    device, buffer, 64, reportCallback, Unmanaged.passUnretained(channel).toOpaque())
                if kind == .accel { box.ok = true }
            }
            self.runLoop = CFRunLoopGetCurrent()
            ready.signal()
            if box.ok { CFRunLoopRun() }
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        th.name = "macsenses.sensor"
        th.qualityOfService = .userInteractive
        th.start()
        ready.wait()

        guard box.ok else { Self.power(false); return false }
        lastSampleTime = Self.now()
        thread = th
        isRunning = true
        return true
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        if let rl = runLoop { CFRunLoopStop(rl) }
        runLoop = nil
        thread = nil
        Self.power(false)
        // Os buffers ficam alocados de propósito: o callback pode estar no meio de uma leitura.
    }

    fileprivate func deliver(_ kind: Channel.Kind, _ ts: UInt64, _ report: UnsafeMutablePointer<UInt8>, _ length: Int) {
        guard length >= 18 else { return }
        let raw = UnsafeRawPointer(report)
        let scale = 1.0 / 65536.0
        let v = Vec3(
            Double(raw.loadUnaligned(fromByteOffset: 6, as: Int32.self)) * scale,
            Double(raw.loadUnaligned(fromByteOffset: 10, as: Int32.self)) * scale,
            Double(raw.loadUnaligned(fromByteOffset: 14, as: Int32.self)) * scale)
        let t = Double(ts) * Self.tickToSeconds
        lastSampleTime = t
        switch kind {
        case .accel: latestAccel = v; onAccel?(t, v)
        case .gyro: latestGyro = v; onGyro?(t, v)
        }
    }
}

private let reportCallback: IOHIDReportWithTimeStampCallback = { context, _, _, _, _, report, length, timestamp in
    guard let context else { return }
    let channel = Unmanaged<MotionSensor.Channel>.fromOpaque(context).takeUnretainedValue()
    channel.sensor.deliver(channel.kind, timestamp, report, length)
}
