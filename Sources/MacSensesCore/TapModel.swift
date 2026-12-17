import Foundation

public enum Side: String, Codable, CaseIterable {
    case left, right
    public var other: Side { self == .left ? .right : .left }
}

public struct Classification {
    /// `nil` quando a batida não parece nenhum dos dois lados (digitação, tranco, batida leve demais).
    public var side: Side?
    /// -1 = bem no padrão da esquerda, +1 = bem no padrão da direita, perto de 0 = em dúvida.
    public var score: Double
    /// Distância ao padrão mais parecido, em múltiplos do que é típico nas batidas calibradas (1 = típico).
    public var strangeness: Double
    /// Perfil (ex.: "mesa", "colo") que melhor combinou com a batida.
    public var profile: String?
}

/// O que o MacSenses aprendeu, numa situação (mesa, colo…), sobre como é uma batida à esquerda e à direita.
///
/// Método: para cada canal da assinatura (forma de onda de um eixo), compara a batida com a forma média
/// da esquerda e da direita. Cada canal "vota" de -1 a +1, e os canais que separaram bem os lados na
/// calibragem têm mais peso. Funciona com poucas batidas e não depende da força da batida.
public struct TapModel: Codable, Equatable {
    public var name: String
    public var meanLeft: [Double]
    public var meanRight: [Double]
    public var channelWeight: [Double]
    /// Distância² entre as formas médias, por canal (normaliza o voto).
    public var channelSeparation: [Double]
    /// Dispersão típica de uma batida em torno da própria média (soma ponderada dos canais).
    public var withinScale: Double
    /// Acerto estimado tirando cada batida e tentando adivinhá-la (leave-one-out).
    public var accuracy: Double
    /// Batidas mais leves que isso (g) são ignoradas: o sinal fica fraco demais para saber o lado.
    public var minStrength: Double
    public var strangeLimit: Double
    /// Ruído de repouso na hora da calibragem (g), só para diagnóstico.
    public var restNoise: Double

    public static let minSamplesPerSide = 4

    public init(name: String, meanLeft: [Double], meanRight: [Double], channelWeight: [Double],
                channelSeparation: [Double], withinScale: Double, accuracy: Double,
                minStrength: Double, strangeLimit: Double, restNoise: Double = 0) {
        self.name = name; self.meanLeft = meanLeft; self.meanRight = meanRight
        self.channelWeight = channelWeight; self.channelSeparation = channelSeparation
        self.withinScale = withinScale; self.accuracy = accuracy
        self.minStrength = minStrength; self.strangeLimit = strangeLimit; self.restNoise = restNoise
    }

    // MARK: Treino

    public static func train(name: String, left: [[Double]], right: [[Double]],
                             strengths: [Double] = [], channels: Int = TapDetector.channelCount) -> TapModel? {
        guard left.count >= minSamplesPerSide, right.count >= minSamplesPerSide,
              let dim = left.first?.count, dim > 0, dim % channels == 0 else { return nil }
        var model = fit(name: name, left: left, right: right, channels: channels)

        var hits = 0
        for i in 0..<left.count {
            var l = left; l.remove(at: i)
            if l.count >= 2, fit(name: name, left: l, right: right, channels: channels).classifyOne(left[i]).score < 0 { hits += 1 }
        }
        for i in 0..<right.count {
            var r = right; r.remove(at: i)
            if r.count >= 2, fit(name: name, left: left, right: r, channels: channels).classifyOne(right[i]).score > 0 { hits += 1 }
        }
        model.accuracy = Double(hits) / Double(left.count + right.count)

        let worst = (left + right).map { model.classifyOne($0).strangeness }.max() ?? 1
        model.strangeLimit = max(5, worst * 3)
        if !strengths.isEmpty {
            let sorted = strengths.sorted()
            model.minStrength = max(0.04, sorted[sorted.count / 2] * 0.35)
        }
        return model
    }

    private static func fit(name: String, left: [[Double]], right: [[Double]], channels: Int) -> TapModel {
        let dim = left[0].count
        let per = dim / channels
        func mean(_ rows: [[Double]]) -> [Double] {
            (0..<dim).map { j in rows.map { $0[j] }.reduce(0, +) / Double(rows.count) }
        }
        let ml = mean(left), mr = mean(right)
        let dof = Double(max(left.count + right.count - 2, 1))
        var weights = [Double](repeating: 0, count: channels)
        var seps = [Double](repeating: 0, count: channels)
        var within = [Double](repeating: 0, count: channels)
        for c in 0..<channels {
            let range = (c * per)..<((c + 1) * per)
            var w = 0.0
            for r in left { for j in range { w += (r[j] - ml[j]) * (r[j] - ml[j]) } }
            for r in right { for j in range { w += (r[j] - mr[j]) * (r[j] - mr[j]) } }
            within[c] = w / dof
            var sep = 0.0
            for j in range { sep += (mr[j] - ml[j]) * (mr[j] - ml[j]) }
            seps[c] = sep
            // Quanto a diferença entre os lados supera a variação normal de cada lado.
            let reliability = sep / (within[c] + 1e-9)
            weights[c] = reliability * reliability   // canais que separam bem mandam muito mais que os fracos
        }
        let wsum = max(weights.reduce(0, +), 1e-9)
        let scale = zip(weights, within).map { $0 * $1 }.reduce(0, +) / wsum
        return TapModel(name: name, meanLeft: ml, meanRight: mr, channelWeight: weights,
                        channelSeparation: seps, withinScale: max(scale, 1e-9), accuracy: 0,
                        minStrength: 0.04, strangeLimit: 5)
    }

    // MARK: Classificação

    /// Placar e estranheza, sem as regras de "ignorar" (usado no treino).
    func classifyOne(_ x: [Double]) -> Classification {
        let channels = channelWeight.count
        guard channels > 0, x.count == meanLeft.count, x.count % channels == 0 else {
            return Classification(side: nil, score: 0, strangeness: .infinity, profile: name)
        }
        let per = x.count / channels
        var vote = 0.0, wsum = 0.0, dl = 0.0, dr = 0.0
        for c in 0..<channels {
            var l = 0.0, r = 0.0
            for j in (c * per)..<((c + 1) * per) {
                l += (x[j] - meanLeft[j]) * (x[j] - meanLeft[j])
                r += (x[j] - meanRight[j]) * (x[j] - meanRight[j])
            }
            let w = channelWeight[c]
            vote += w * (l - r) / max(channelSeparation[c], 1e-9)
            wsum += w
            dl += w * l; dr += w * r
        }
        let score = wsum > 1e-9 ? max(-2, min(2, vote / wsum)) : 0
        let strangeness = min(dl, dr) / (withinScale * max(wsum, 1e-9))
        return Classification(side: score < 0 ? .left : .right, score: score, strangeness: strangeness, profile: name)
    }

    public func classify(_ x: [Double], strength: Double = .infinity) -> Classification {
        var c = classifyOne(x)
        if strength < minStrength || c.strangeness > strangeLimit || abs(c.score) < 0.25 { c.side = nil }
        return c
    }
}

/// Todos os perfis calibrados. Cada batida é comparada com todos e vale o perfil que mais se parece com ela,
/// então o MacSenses troca sozinho entre mesa e colo, sem precisar adivinhar onde o Mac está.
public enum TapClassifier {
    public static func classify(_ x: [Double], strength: Double, models: [TapModel]) -> Classification? {
        let results = models.map { $0.classify(x, strength: strength) }
        return results.min { $0.strangeness < $1.strangeness }
    }
}
