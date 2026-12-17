import Foundation
import IOKit
import IOKit.hid

/// Lê o ângulo da tampa (0° fechada, ~180° aberta de vez), medido por um sensor na dobradiça.
///
/// Os MacBooks com Apple Silicon mostram esse sensor como um dispositivo HID da Apple (página 0x20 "Sensor",
/// uso 0x8A "Orientação", produto 0x8104 "las"). Também não é documentado pela Apple. A leitura é sob
/// demanda (um "feature report"), sem fluxo contínuo: custa quase nada.
public final class LidSensor {
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private var triedOpen = false

    public init() {}

    private func open() {
        triedOpen = true
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(m, [kIOHIDPrimaryUsagePageKey: 0x20, kIOHIDPrimaryUsageKey: 0x8A] as CFDictionary)
        guard IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return }
        let devices = (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? []
        let apple = devices.first { (IOHIDDeviceGetProperty($0, kIOHIDProductIDKey as CFString) as? Int) == 0x8104 }
        device = apple ?? devices.first
        manager = m
    }

    /// Ângulo em graus, ou `nil` se este Mac não tem o sensor (ou ele não respondeu).
    public func read() -> Double? {
        if !triedOpen { open() }
        guard let device else { return nil }
        var buffer = [UInt8](repeating: 0, count: 8)
        var length = buffer.count
        guard IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 1, &buffer, &length) == kIOReturnSuccess,
              length >= 3 else { return nil }
        let angle = Double(Int(buffer[1]) | Int(buffer[2]) << 8)
        return (0...360).contains(angle) ? angle : nil
    }

    public var isAvailable: Bool { read() != nil }
}
