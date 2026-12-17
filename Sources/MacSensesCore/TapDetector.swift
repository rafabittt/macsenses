import Foundation

/// Uma batida detectada no corpo do Mac.
public struct TapEvent {
    /// Instante em que a batida começou (relógio de `MotionSensor.now()`).
    public var time: Double
    /// Pico da vibração, em g (depois de tirar a gravidade). Batida firme > batida leve.
    public var strength: Double
    /// Assinatura da batida (veja `TapDetector.featureCount`), usada para saber esquerda ou direita.
    public var features: [Double]
    /// `false` quando a vibração não parece uma batida (balanço, arrasto, carregar o Mac).
    public var accepted: Bool
    public var rejectReason: String?
    /// Janela crua usada na análise (para diagnóstico e calibragem).
    public var accelWindow: [Vec3]
    public var gyroWindow: [Vec3]
}

/// Acha batidas no sinal do acelerômetro/giroscópio.
///
/// Ideia: tirar a gravidade (filtro passa-alta), ver quando a vibração passa de um limite, juntar
/// ~45 ms de sinal e extrair uma "assinatura" (direção do primeiro impulso, como a vibração se
/// distribui nos 3 eixos e como o giroscópio girou). Quem decide se foi esquerda ou direita é o
/// `TapModel`, treinado na calibragem.
public final class TapDetector {
    /// Canais da assinatura: aceleração X, Y e giro X, Y, Z (o eixo Z da aceleração é a referência).
    public static let channelCount = 5
    /// Amostras por canal: `pre` antes do pico da pancada + `post` depois (~1,25 ms cada).
    public static let samplesPerChannel = 26
    public static let featureCount = channelCount * samplesPerChannel

    /// Limite de vibração (em g) para considerar uma batida.
    public var threshold: Double = 0.06
    /// Quanto da vibração pode sobrar no fim da janela (em relação ao pico) sem ser "vibração longa".
    /// A tela do Mac balança mais tempo depois de um toque do que o corpo, então o modo tela afrouxa isso.
    public var maxTailRatio: Double = 0.6
    public var onTap: ((TapEvent) -> Void)?
    /// Vibração instantânea (g), só para medidores na tela.
    public private(set) var level: Double = 0
    private var peakSinceRead: Double = 0
    /// Maior vibração (g) desde a última chamada. Usado pelo traço ao vivo da janela.
    public func takePeak() -> Double { let p = peakSinceRead; peakSinceRead = 0; return p }
    /// Ruído de repouso (g): sobe quando o Mac está no colo ou numa superfície que vibra.
    public var restNoise: Double { noise }

    // Parâmetros
    private let highPassTau = 0.030
    private let windowLength = 0.060
    private let preRoll = 0.012
    private let minGap = 0.090

    // Filtros
    private var accelLP: Vec3?
    private var gyroLP: Vec3?
    private var gyroSlow = Vec3.zero
    private var lastAccelT = 0.0
    private var lastGyroT = 0.0
    private var noise = 0.002

    // Janelas recentes (já sem gravidade)
    private var accelRing: [(t: Double, v: Vec3)] = []
    private var gyroRing: [(t: Double, v: Vec3)] = []

    private enum State { case idle, collecting, cooldown }
    private var state = State.idle
    private var t0 = 0.0
    private var peak = 0.0
    private var quietSince: Double?

    public init() {}

    public func reset() {
        accelLP = nil; gyroLP = nil; gyroSlow = .zero
        lastAccelT = 0; lastGyroT = 0
        accelRing.removeAll(); gyroRing.removeAll()
        state = .idle; quietSince = nil
    }

    // MARK: Entrada

    public func feedGyro(_ t: Double, _ v: Vec3) {
        let dt = Self.step(&lastGyroT, t)
        let alpha = 1 - exp(-dt / highPassTau)
        var lp = gyroLP ?? v
        lp = lp + (v - lp) * alpha
        gyroLP = lp
        // Média lenta: se o Mac está sendo girado/carregado, não é batida.
        gyroSlow = gyroSlow + (v - gyroSlow) * (1 - exp(-dt / 0.4))
        gyroRing.append((t, v - lp))
        if gyroRing.count > 2048 { gyroRing.removeFirst(1024) }
    }

    public func feedAccel(_ t: Double, _ v: Vec3) {
        let dt = Self.step(&lastAccelT, t)
        let alpha = 1 - exp(-dt / highPassTau)
        var lp = accelLP ?? v
        lp = lp + (v - lp) * alpha
        accelLP = lp
        let hp = v - lp
        let m = hp.norm
        level = m
        if m > peakSinceRead { peakSinceRead = m }
        accelRing.append((t, hp))
        if accelRing.count > 2048 { accelRing.removeFirst(1024) }
        advance(t: t, dt: dt, m: m)
    }

    private static func step(_ last: inout Double, _ t: Double) -> Double {
        let dt = last == 0 ? 0.00125 : min(max(t - last, 0.0001), 0.05)
        last = t
        return dt
    }

    // MARK: Máquina de estados

    private var effectiveThreshold: Double { max(threshold, noise * 8) }

    private func advance(t: Double, dt: Double, m: Double) {
        switch state {
        case .idle:
            if m < effectiveThreshold * 0.5 { noise += (m - noise) * (1 - exp(-dt / 2.0)) }
            if m >= effectiveThreshold {
                state = .collecting
                t0 = t
                peak = m
            }
        case .collecting:
            peak = max(peak, m)
            if t - t0 >= windowLength {
                finalize()
                state = .cooldown
                quietSince = nil
            }
        case .cooldown:
            if m < effectiveThreshold * 0.4 {
                if quietSince == nil { quietSince = t }
            } else {
                quietSince = nil
            }
            let quietEnough = quietSince.map { t - $0 >= 0.008 } ?? false
            if (t - t0 >= minGap && quietEnough) || t - t0 >= 0.4 {
                state = .idle
                if m >= effectiveThreshold { advance(t: t, dt: dt, m: m) }
            }
        }
    }

    // MARK: Análise da janela

    private func finalize() {
        let lo = t0 - preRoll
        let hi = t0 + windowLength
        let a = accelRing.filter { $0.t >= lo && $0.t < hi }
        let g = gyroRing.filter { $0.t >= lo && $0.t < hi }
        guard a.count >= 12 else { return }

        let peakMag = a.map { $0.v.norm }.max() ?? 0
        var accepted = true
        var reason: String?

        // 1) Batida é um pulso curto. Vibração que continua forte até o fim da janela é balanço/arrasto.
        let tail = a.filter { $0.t >= t0 + windowLength - 0.012 }
        let tailMean = tail.isEmpty ? 0 : tail.map { $0.v.norm }.reduce(0, +) / Double(tail.count)
        if tailMean > peakMag * maxTailRatio { accepted = false; reason = "vibração longa" }

        // 2) Mac sendo girado ou carregado.
        if gyroSlow.norm > 45 { accepted = false; reason = "Mac em movimento" }

        let features = Self.features(accel: a, gyro: g)
        let event = TapEvent(
            time: t0, strength: peakMag, features: features,
            accepted: accepted, rejectReason: reason,
            accelWindow: a.map { $0.v }, gyroWindow: g.map { $0.v })
        onTap?(event)
    }

    /// Assinatura da batida = a **forma da onda** dos eixos X (aceleração) e X/Y/Z (giro) em volta do pico da
    /// pancada vertical (eixo Z), dividida pela força da pancada. Esquerda e direita fazem o Mac balançar
    /// para lados diferentes, e isso aparece na fase dessas ondas em relação ao Z (medido nas batidas reais).
    /// Dividir pela força deixa a assinatura igual para batida leve ou firme.
    static func features(accel a: [(t: Double, v: Vec3)], gyro g: [(t: Double, v: Vec3)]) -> [Double] {
        let pre = 6
        var f = [Double](repeating: 0, count: featureCount)
        guard a.count > 4 else { return f }

        // Pico da pancada: primeiro extremo do Z com pelo menos metade da força máxima.
        let zPeak = a.map { abs($0.v.z) }.max() ?? 0
        guard zPeak > 1e-4 else { return f }
        var idx = a.firstIndex { abs($0.v.z) >= zPeak * 0.5 } ?? 0
        while idx + 1 < a.count, abs(a[idx + 1].v.z) > abs(a[idx].v.z) { idx += 1 }
        let sign: Double = a[idx].v.z >= 0 ? 1 : -1   // vira o sinal para a pancada começar sempre "para cima"
        let scale = sign / zPeak

        // Giro alinhado no tempo com cada amostra de aceleração (os dois chegam a 800 Hz).
        var gi = 0
        func gyro(at t: Double) -> Vec3 {
            guard !g.isEmpty else { return .zero }
            while gi + 1 < g.count, abs(g[gi + 1].t - t) <= abs(g[gi].t - t) { gi += 1 }
            return g[gi].v
        }
        let gyroScale = 0.01

        for k in 0..<samplesPerChannel {
            let j = min(max(idx - pre + k, 0), a.count - 1)
            let av = a[j].v
            let gv = gyro(at: a[j].t)
            f[0 * samplesPerChannel + k] = av.x * scale
            f[1 * samplesPerChannel + k] = av.y * scale
            f[2 * samplesPerChannel + k] = gv.x * scale * gyroScale
            f[3 * samplesPerChannel + k] = gv.y * scale * gyroScale
            f[4 * samplesPerChannel + k] = gv.z * scale * gyroScale
        }
        return f
    }
}
