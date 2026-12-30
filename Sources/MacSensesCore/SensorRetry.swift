/// Usa o relógio da vigia existente, sem criar outro timer.
public struct SensorRetry {
    private var nextAttempt = 0.0
    private var delay = 1.0

    public init() {}

    public mutating func update(requested: Bool, now: Double, start: () -> Bool) -> Bool {
        guard requested else {
            self = SensorRetry()
            return false
        }
        guard now >= nextAttempt else { return false }
        if start() {
            self = SensorRetry()
            return true
        }
        nextAttempt = now + delay
        delay = min(30, delay * 2)
        return false
    }
}
