import Foundation

/// Como a tela do Mac é dividida em zonas de toque (vista de frente, de quem usa o Mac).
public enum ZoneGrid: Int, Codable, CaseIterable {
    case four = 4, six = 6, nine = 9

    /// 2×2, 3×2 (três colunas, duas linhas) ou 3×3.
    public var columns: Int { self == .four ? 2 : 3 }
    public var rows: Int { self == .nine ? 3 : 2 }
    public var count: Int { rawValue }
    public var title: String { "\(rawValue) zonas" }
    public var layoutName: String { "\(columns)×\(rows)" }

    /// Zonas numeradas da esquerda para a direita, de cima para baixo.
    public func position(_ zone: Int) -> (column: Int, row: Int) { (zone % columns, zone / columns) }

    public func name(_ zone: Int) -> String {
        let p = position(zone)
        if columns == 3 && rows == 3 && p.column == 1 && p.row == 1 { return "Centro" }
        let col = columns == 2 ? ["esquerda", "direita"][p.column] : ["esquerda", "centro", "direita"][p.column]
        let row = rows == 2 ? ["cima", "baixo"][p.row] : ["cima", "meio", "baixo"][p.row]
        let text = row + " · " + col
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Chave usada para guardar a ação de cada zona de cada divisão.
    public func slotKey(_ zone: Int) -> String { "z\(rawValue).\(zone)" }
}

public struct ZoneClassification {
    /// `nil` quando a batida não parece nenhuma zona calibrada, ou quando duas zonas empatam.
    public var zone: Int?
    /// Zona mais parecida, mesmo quando a batida foi ignorada (para diagnóstico).
    public var best: Int
    /// 0 = empate com a segunda zona mais parecida, perto de 1 = bem distinta.
    public var margin: Double
    /// Distância ao padrão da zona mais parecida, em múltiplos do que é típico nas batidas calibradas (1 = típico).
    public var strangeness: Double
    public var profile: String?
}

/// O que o MacSenses aprendeu, numa situação (mesa, colo…), sobre como é uma batida em cada zona da tela.
///
/// Uma batida na tela balança o Mac em volta da dobradiça de um jeito que depende de onde o dedo bateu.
/// Para cada canal da assinatura (a forma da onda de um eixo), compara a batida com a forma média de cada
/// zona, em unidades da variação normal das batidas. Os canais que separam bem as zonas na calibragem
/// pesam mais. É a versão com várias zonas do `TapModel`.
public struct ZoneModel: Codable, Equatable {
    public var name: String
    public var grid: ZoneGrid
    public var means: [[Double]]
    /// Variação típica de cada número da assinatura dentro de uma mesma zona.
    public var sigma: [Double]
    /// Peso de cada grupo (canal) de números.
    public var groupWeight: [Double]
    /// Acerto estimado tirando cada batida e tentando adivinhá-la (leave-one-out).
    public var accuracy: Double
    /// Acerto estimado por zona (para mostrar qual zona está confusa).
    public var zoneAccuracy: [Double]
    public var minStrength: Double
    public var strangeLimit: Double
    public var minMargin: Double
    public var restNoise: Double
    /// Ângulo da tampa na calibragem (graus). A tela balança diferente em outro ângulo.
    public var lidAngle: Double? = nil

    public static let minSamplesPerZone = 3

    /// Números extras no fim da assinatura (além das formas de onda), cada um vira um grupo próprio.
    /// Hoje: log10 da força da batida.
    public static let extraCount = 1
    public static var featureCount: Int { TapDetector.featureCount + extraCount }

    /// Assinatura usada nas zonas: a da batida mais a força (bater perto ou longe da dobradiça muda a força).
    public static func features(_ tapFeatures: [Double], strength: Double) -> [Double] {
        tapFeatures + [log10(max(strength, 1e-4))]
    }

    // MARK: Grupos

    /// Canais da forma de onda (cada um com várias amostras) + um grupo por número extra.
    static func groups(dim: Int) -> [Range<Int>] {
        let wave = TapDetector.featureCount
        let per = TapDetector.samplesPerChannel
        guard dim >= wave else { return [0..<dim] }
        var g = (0..<TapDetector.channelCount).map { ($0 * per)..<(($0 + 1) * per) }
        for j in wave..<dim { g.append(j..<(j + 1)) }
        return g
    }

    // MARK: Treino

    /// `samples[z]` = assinaturas das batidas da zona `z` (já com `features(_:strength:)`).
    public static func train(name: String, grid: ZoneGrid, samples: [[[Double]]], strengths: [Double] = []) -> ZoneModel? {
        guard samples.count == grid.count,
              samples.allSatisfy({ $0.count >= minSamplesPerZone }),
              let dim = samples.first?.first?.count, dim > 0,
              samples.allSatisfy({ $0.allSatisfy { $0.count == dim } }) else { return nil }
        var model = fit(name: name, grid: grid, samples: samples)

        // Leave-one-out: tira cada batida, treina com o resto e vê se a zona é adivinhada.
        var hitsPerZone = [Int](repeating: 0, count: grid.count)
        for z in 0..<grid.count {
            for i in 0..<samples[z].count {
                var s = samples
                let x = s[z].remove(at: i)
                if s[z].count >= 2, fit(name: name, grid: grid, samples: s).distances(x).best == z { hitsPerZone[z] += 1 }
            }
        }
        let total = samples.map(\.count).reduce(0, +)
        model.accuracy = Double(hitsPerZone.reduce(0, +)) / Double(total)
        model.zoneAccuracy = (0..<grid.count).map { Double(hitsPerZone[$0]) / Double(samples[$0].count) }

        let worst = samples.enumerated().flatMap { z, rows in rows.map { model.distances($0).d[z] } }.max() ?? 1
        model.strangeLimit = max(4, worst * 3)
        if !strengths.isEmpty {
            let sorted = strengths.sorted()
            model.minStrength = max(0.008, sorted[sorted.count / 2] * 0.3)
        }
        return model
    }

    private static func fit(name: String, grid: ZoneGrid, samples: [[[Double]]]) -> ZoneModel {
        let K = samples.count
        let dim = samples[0][0].count
        let means: [[Double]] = samples.map { rows in
            (0..<dim).map { j in rows.map { $0[j] }.reduce(0, +) / Double(rows.count) }
        }
        let dof = Double(max(samples.map { $0.count - 1 }.reduce(0, +), 1))
        var variance = [Double](repeating: 0, count: dim)
        for (k, rows) in samples.enumerated() {
            for r in rows { for j in 0..<dim { variance[j] += (r[j] - means[k][j]) * (r[j] - means[k][j]) } }
        }
        variance = variance.map { $0 / dof }
        let n = Double(samples.map(\.count).reduce(0, +)) / Double(K)

        var sigma = [Double](repeating: 1, count: dim)
        var weights: [Double] = []
        for g in groups(dim: dim) {
            let avg = g.map { variance[$0] }.reduce(0, +) / Double(g.count)
            // Encolhe a variação de cada número para a média do grupo: com poucas batidas, a variância
            // de um número isolado é quase sempre mal estimada.
            for j in g { sigma[j] = 0.5 * variance[j] + 0.5 * avg + 1e-9 }
            // Quanto as formas médias das zonas se afastam, em relação à variação normal. Desconta o que
            // sobraria só de ruído (as médias de poucas batidas também balançam).
            var between = 0.0
            for j in g {
                let grand = means.map { $0[j] }.reduce(0, +) / Double(K)
                between += means.map { ($0[j] - grand) * ($0[j] - grand) }.reduce(0, +) / Double(K)
            }
            let within = g.map { variance[$0] }.reduce(0, +) + 1e-12
            let noiseFloor = within * Double(K - 1) / (Double(K) * n)
            let f = max(0, between - noiseFloor) / within
            weights.append(f * f)
        }
        // Se nada separou (calibragem ruim), todos os grupos valem igual em vez de zerar tudo.
        if weights.reduce(0, +) < 1e-9 { weights = weights.map { _ in 1 } }
        return ZoneModel(name: name, grid: grid, means: means, sigma: sigma, groupWeight: weights,
                         accuracy: 0, zoneAccuracy: [], minStrength: 0.01, strangeLimit: 4,
                         minMargin: 0.05, restNoise: 0)
    }

    // MARK: Classificação

    /// Distância (normalizada: ~1 = típico) de `x` ao padrão de cada zona.
    func distances(_ x: [Double]) -> (d: [Double], best: Int, margin: Double) {
        let groups = Self.groups(dim: sigma.count)
        let wsum = max(groupWeight.reduce(0, +), 1e-9)
        guard x.count == sigma.count, groups.count == groupWeight.count else {
            return ([Double](repeating: .infinity, count: means.count), 0, 0)
        }
        let d: [Double] = means.map { mu in
            var total = 0.0
            for (g, w) in zip(groups, groupWeight) where w > 0 {
                var s = 0.0
                for j in g { s += (x[j] - mu[j]) * (x[j] - mu[j]) / sigma[j] }
                total += w * s / Double(g.count)
            }
            return total / wsum
        }
        let order = d.indices.sorted { d[$0] < d[$1] }
        let best = order[0]
        let second = d[order[1]], first = d[best]
        let margin = (second - first) / max(second + first, 1e-12)
        return (d, best, margin)
    }

    public func classify(_ x: [Double], strength: Double) -> ZoneClassification {
        let r = distances(x)
        let strangeness = r.d[r.best]
        var zone: Int? = r.best
        if strength < minStrength || strangeness > strangeLimit || r.margin < minMargin { zone = nil }
        return ZoneClassification(zone: zone, best: r.best, margin: r.margin, strangeness: strangeness, profile: name)
    }
}

/// Todos os perfis de zonas calibrados para a divisão atual. Cada batida vale no perfil que mais se parece com ela.
public enum ZoneClassifier {
    public static func classify(_ x: [Double], strength: Double, models: [ZoneModel]) -> ZoneClassification? {
        models.map { $0.classify(x, strength: strength) }.min { $0.strangeness < $1.strangeness }
    }
}
