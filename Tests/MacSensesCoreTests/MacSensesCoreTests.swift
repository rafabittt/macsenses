import XCTest
@testable import MacSensesCore

/// Gera o sinal de um MacBook parado (gravidade + ruído) com batidas sintéticas.
private struct Synth {
    var rate = 800.0
    var noise = 0.0015
    var rng = SystemRandomNumberGenerator()

    /// Uma batida: oscilação amortecida numa direção, com giro de sinal dependente do lado.
    struct Tap { var at: Double; var amp: Double; var dir: Vec3; var gyro: Vec3 }

    mutating func run(seconds: Double, taps: [Tap], into d: TapDetector) {
        let n = Int(seconds * rate)
        for i in 0..<n {
            let t = 100 + Double(i) / rate
            var a = Vec3(0.01, -0.02, -0.99)
            var g = Vec3.zero
            for tap in taps {
                let dt = t - (100 + tap.at)
                if dt >= 0 && dt < 0.12 {
                    let env = exp(-dt / 0.008) * sin(2 * .pi * 110 * dt)
                    a = a + tap.dir * (tap.amp * env)
                    g = g + tap.gyro * (env * 40)
                }
            }
            a = a + Vec3(Double.random(in: -noise...noise, using: &rng),
                         Double.random(in: -noise...noise, using: &rng),
                         Double.random(in: -noise...noise, using: &rng))
            d.feedGyro(t, g + Vec3(0.05, -0.04, 0.03))
            d.feedAccel(t, a)
        }
    }
}

final class DetectorTests: XCTestCase {
    func testDetectsSingleTap() {
        let d = TapDetector(); d.threshold = 0.05
        var events: [TapEvent] = []
        d.onTap = { events.append($0) }
        var s = Synth()
        s.run(seconds: 2, taps: [.init(at: 1.0, amp: 0.4, dir: Vec3(0.1, 0.2, 1), gyro: Vec3(1, 0, 0))], into: d)
        XCTAssertEqual(events.count, 1)
        XCTAssertTrue(events.first?.accepted ?? false)
        XCTAssertEqual(events.first?.features.count, TapDetector.featureCount)
        XCTAssertEqual(events.first?.time ?? 0, 101.0, accuracy: 0.02)
    }

    func testIgnoresSilenceAndSmallBumps() {
        let d = TapDetector(); d.threshold = 0.05
        var n = 0
        d.onTap = { _ in n += 1 }
        var s = Synth()
        s.run(seconds: 3, taps: [.init(at: 1.0, amp: 0.02, dir: Vec3(0, 0, 1), gyro: .zero)], into: d)
        XCTAssertEqual(n, 0)
    }

    func testSeparatesDoubleTap() {
        let d = TapDetector(); d.threshold = 0.05
        var events: [TapEvent] = []
        d.onTap = { events.append($0) }
        var s = Synth()
        let dir = Vec3(0.1, 0.2, 1)
        s.run(seconds: 2, taps: [
            .init(at: 0.8, amp: 0.4, dir: dir, gyro: Vec3(1, 0, 0)),
            .init(at: 0.95, amp: 0.4, dir: dir, gyro: Vec3(1, 0, 0)),
        ], into: d)
        XCTAssertEqual(events.count, 2)
    }

    func testRejectsLongShaking() {
        let d = TapDetector(); d.threshold = 0.05
        var events: [TapEvent] = []
        d.onTap = { events.append($0) }
        // Tremor contínuo de 120 ms em vez de um pulso curto.
        for i in 0..<1600 {
            let t = 100 + Double(i) / 800
            var a = Vec3(0, 0, -1)
            if t > 100.8 && t < 101.1 { a = a + Vec3(0, 0, sin(2 * .pi * 40 * t) >= 0 ? 0.3 : -0.3) }
            d.feedGyro(t, .zero)
            d.feedAccel(t, a)
        }
        XCTAssertTrue(events.allSatisfy { !$0.accepted })
    }
}

final class ModelTests: XCTestCase {
    private func samples(side: Side, n: Int) -> [[Double]] {
        let d = TapDetector(); d.threshold = 0.05
        var out: [[Double]] = []
        d.onTap = { out.append($0.features) }
        var s = Synth()
        let sign: Double = side == .left ? -1 : 1
        let taps = (0..<n).map { i in
            Synth.Tap(at: 0.5 + Double(i) * 0.6,
                      amp: Double.random(in: 0.25...0.6),
                      dir: Vec3(0.35 * sign, 0.1, 1),
                      gyro: Vec3(sign, 0.1, 0))
        }
        s.run(seconds: 0.5 + Double(n) * 0.6 + 0.5, taps: taps, into: d)
        return out
    }

    func testLearnsLeftFromRight() {
        let l = samples(side: .left, n: 8), r = samples(side: .right, n: 8)
        XCTAssertEqual(l.count, 8); XCTAssertEqual(r.count, 8)
        let model = TapModel.train(name: "mesa", left: l, right: r)
        XCTAssertNotNil(model)
        XCTAssertGreaterThan(model!.accuracy, 0.9)
        let testL = samples(side: .left, n: 5), testR = samples(side: .right, n: 5)
        XCTAssertTrue(testL.allSatisfy { model!.classify($0).side == .left })
        XCTAssertTrue(testR.allSatisfy { model!.classify($0).side == .right })
    }

    func testNeedsEnoughSamples() {
        XCTAssertNil(TapModel.train(name: "x", left: [[0, 1, 0, 1, 0]], right: [[1, 0, 1, 0, 1]]))
    }

    func testPicksTheProfileThatFits() {
        // Dois "ambientes": no segundo, a forma da onda é bem diferente (colo). Cada batida deve achar o seu.
        let mesa = TapModel.train(name: "mesa", left: samples(side: .left, n: 6), right: samples(side: .right, n: 6))!
        func lapSamples(_ side: Side) -> [[Double]] {
            samples(side: side, n: 6).map { f in f.enumerated().map { i, v in i % 3 == 0 ? -v : v * 0.5 + 0.2 } }
        }
        let colo = TapModel.train(name: "colo", left: lapSamples(.left), right: lapSamples(.right))!
        let models = [mesa, colo]
        let probeMesa = samples(side: .right, n: 3)
        XCTAssertTrue(probeMesa.allSatisfy { TapClassifier.classify($0, strength: 0.3, models: models)?.profile == "mesa" })
        let probeColo = lapSamples(.left)
        XCTAssertTrue(probeColo.allSatisfy { TapClassifier.classify($0, strength: 0.3, models: models)?.profile == "colo" })
    }

    func testIgnoresTapsThatAreTooWeak() {
        let m = TapModel.train(name: "mesa", left: samples(side: .left, n: 6), right: samples(side: .right, n: 6), strengths: [0.3, 0.3, 0.3])!
        XCTAssertNil(m.classify(samples(side: .left, n: 1)[0], strength: 0.02).side)
    }

    /// Batidas reais, na mesa, gravadas pela calibragem (MacBook com Apple Silicon, 16/12/2026).
    func testRealDeskTapsAreSeparable() throws {
        struct Row: Decodable { var strength: Double; var accel: [[Double]]; var gyro: [[Double]] }
        struct Dump: Decodable { var left: [Row]; var right: [Row] }
        let url = Bundle.module.url(forResource: "mesa-real", withExtension: "json", subdirectory: "Fixtures")!
        let dump = try JSONDecoder().decode(Dump.self, from: Data(contentsOf: url))
        func feats(_ r: Row) -> [Double] {
            let a = r.accel.enumerated().map { (t: Double($0.offset) * 0.00125, v: Vec3($0.element[0], $0.element[1], $0.element[2])) }
            let g = r.gyro.enumerated().map { (t: Double($0.offset) * 0.00125, v: Vec3($0.element[0], $0.element[1], $0.element[2])) }
            return TapDetector.features(accel: a, gyro: g)
        }
        let left = dump.left.filter { $0.strength > 0.05 }, right = dump.right.filter { $0.strength > 0.05 }
        let model = TapModel.train(name: "mesa", left: left.map(feats), right: right.map(feats),
                                   strengths: (left + right).map(\.strength))
        XCTAssertNotNil(model)
        XCTAssertGreaterThanOrEqual(model!.accuracy, 0.9, "acerto leave-one-out nas batidas reais")
    }
}

final class GrouperTests: XCTestCase {
    func testSingleFiresImmediatelyWhenNoDoubleConfigured() {
        let g = GestureGrouper()
        g.hasAction = { side, count in side == .left && count == 1 }
        XCTAssertEqual(g.tap(.left, at: 1.0), [Gesture(side: .left, count: 1)])
        XCTAssertNil(g.deadline)
    }

    func testWaitsForDoubleWhenConfigured() {
        let g = GestureGrouper()
        g.hasAction = { _, _ in true }
        XCTAssertEqual(g.tap(.left, at: 1.0), [])
        XCTAssertNil(g.poll(at: 1.2))
        XCTAssertEqual(g.poll(at: 1.5), Gesture(side: .left, count: 1))
    }

    func testDoubleAndTripleAreGrouped() {
        let g = GestureGrouper()
        XCTAssertEqual(g.tap(.right, at: 1.0), [])
        XCTAssertEqual(g.tap(.right, at: 1.2), [])
        XCTAssertEqual(g.tap(.right, at: 1.4), [Gesture(side: .right, count: 3)])
        XCTAssertNil(g.deadline)
    }

    func testSwitchingSidesFlushesPending() {
        let g = GestureGrouper()
        XCTAssertEqual(g.tap(.left, at: 1.0), [])
        XCTAssertEqual(g.tap(.right, at: 1.2), [Gesture(side: .left, count: 1)])
        XCTAssertEqual(g.poll(at: 1.7), Gesture(side: .right, count: 1))
    }

    func testSlowTapsAreSeparateGestures() {
        let g = GestureGrouper()
        XCTAssertEqual(g.tap(.left, at: 1.0), [])
        XCTAssertEqual(g.tap(.left, at: 2.0), [Gesture(side: .left, count: 1)])
    }
}

final class ZoneTests: XCTestCase {
    /// Assinaturas sintéticas: cada zona tem uma forma de onda própria (em 2 dos 5 canais) + ruído.
    private func samples(grid: ZoneGrid, perZone n: Int, noise: Double = 0.15, seed: UInt64 = 7) -> [[[Double]]] {
        var rng = SplitMix(seed: seed)
        let per = TapDetector.samplesPerChannel
        return (0..<grid.count).map { z in
            (0..<n).map { _ in
                var f = [Double](repeating: 0, count: TapDetector.featureCount)
                for k in 0..<per {
                    let t = Double(k)
                    f[0 * per + k] = sin(t * 0.5 + Double(z) * 0.7) * 0.5 + rng.next(noise)
                    f[2 * per + k] = cos(t * 0.35 + Double(z) * 1.1) * 0.4 + rng.next(noise)
                    f[1 * per + k] = rng.next(noise)            // canais sem informação
                    f[3 * per + k] = rng.next(noise)
                    f[4 * per + k] = rng.next(noise)
                }
                return ZoneModel.features(f, strength: 0.05 + rng.next(0.005))
            }
        }
    }

    func testGridLayout() {
        XCTAssertEqual(ZoneGrid.four.count, 4)
        XCTAssertEqual(ZoneGrid.six.columns, 3); XCTAssertEqual(ZoneGrid.six.rows, 2)
        XCTAssertEqual(ZoneGrid.nine.columns * ZoneGrid.nine.rows, 9)
        XCTAssertEqual(ZoneGrid.four.name(0), "Cima · esquerda")
        XCTAssertEqual(ZoneGrid.four.name(3), "Baixo · direita")
        XCTAssertEqual(ZoneGrid.nine.name(4), "Centro")
        XCTAssertEqual(ZoneGrid.six.name(4), "Baixo · centro")
        XCTAssertEqual(ZoneGrid.nine.position(5).column, 2); XCTAssertEqual(ZoneGrid.nine.position(5).row, 1)
    }

    func testLearnsEveryGrid() {
        for grid in ZoneGrid.allCases {
            let train = samples(grid: grid, perZone: 5)
            let model = ZoneModel.train(name: "mesa", grid: grid, samples: train)
            XCTAssertNotNil(model, "\(grid)")
            XCTAssertGreaterThan(model!.accuracy, 0.9, "\(grid) leave-one-out")
            XCTAssertEqual(model!.zoneAccuracy.count, grid.count)
            // Batidas novas (outra semente): cada uma deve cair na zona certa.
            let test = samples(grid: grid, perZone: 4, seed: 99)
            var right = 0, total = 0
            for (z, rows) in test.enumerated() { for x in rows { total += 1; if model!.classify(x, strength: 0.05).zone == z { right += 1 } } }
            XCTAssertGreaterThanOrEqual(Double(right) / Double(total), 0.9, "\(grid) batidas novas")
        }
    }

    func testNeedsEnoughSamplesPerZone() {
        XCTAssertNil(ZoneModel.train(name: "x", grid: .four, samples: samples(grid: .four, perZone: 2)))
        XCTAssertNil(ZoneModel.train(name: "x", grid: .six, samples: samples(grid: .four, perZone: 5)))
    }

    func testIgnoresWeakAndStrangeTaps() {
        let grid = ZoneGrid.four
        let train = samples(grid: grid, perZone: 6)
        let model = ZoneModel.train(name: "mesa", grid: grid, samples: train, strengths: [0.05, 0.05, 0.05])!
        XCTAssertNil(model.classify(train[0][0], strength: 0.001).zone, "leve demais")
        // Uma assinatura que não parece nenhuma zona (ruído grande).
        let weird = [Double](repeating: 3, count: ZoneModel.featureCount)
        XCTAssertNil(model.classify(weird, strength: 0.05).zone, "estranha")
    }

    func testPicksTheProfileThatFits() {
        let grid = ZoneGrid.four
        let mesa = ZoneModel.train(name: "mesa", grid: grid, samples: samples(grid: grid, perZone: 6, seed: 1))!
        // "Colo": outro tipo de superfície, formas de onda deslocadas.
        let colo = ZoneModel.train(name: "colo", grid: grid, samples: samples(grid: grid, perZone: 6, seed: 2).map { rows in
            rows.map { $0.enumerated().map { i, v in i % 2 == 0 ? -v * 0.6 + 0.3 : v } }
        })!
        let probe = samples(grid: grid, perZone: 3, seed: 3)
        XCTAssertTrue(probe.flatMap { $0 }.allSatisfy { ZoneClassifier.classify($0, strength: 0.05, models: [mesa, colo])?.profile == "mesa" })
    }

    func testModelSurvivesEncodeDecode() throws {
        let m = ZoneModel.train(name: "mesa", grid: .six, samples: samples(grid: .six, perZone: 5))!
        let back = try JSONDecoder().decode(ZoneModel.self, from: JSONEncoder().encode(m))
        XCTAssertEqual(back, m)
    }
}

/// Gerador pseudoaleatório com semente fixa, para testes repetíveis.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func raw() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    /// Número em -a...a.
    mutating func next(_ a: Double) -> Double { (Double(raw() % 100_000) / 50_000 - 1) * a }
}

final class EdgeSliderTests: XCTestCase {
    private func slide(_ s: EdgeSlider, id: Int = 1, from a: (Double, Double), to b: (Double, Double), frames: Int = 20) -> [EdgeEvent] {
        var out: [EdgeEvent] = []
        for i in 0...frames {
            let f = Double(i) / Double(frames)
            out += s.update([TouchPoint(id: id, x: a.0 + (b.0 - a.0) * f, y: a.1 + (b.1 - a.1) * f)])
        }
        return out
    }

    func testSlideUpTheRightEdgeGivesSteps() {
        let s = EdgeSlider()
        s.stepSize = { _ in 0.1 }
        let ev = slide(s, from: (0.96, 0.2), to: (0.96, 0.8))
        XCTAssertEqual(ev.first, .began(.right))
        let steps = ev.compactMap { if case .step(.right, let n) = $0 { return n } else { return nil } }
        XCTAssertTrue(steps.allSatisfy { $0 == 1 })
        XCTAssertGreaterThanOrEqual(steps.count, 4)
        XCTAssertLessThanOrEqual(steps.count, 6)
        XCTAssertEqual(s.update([]), [.ended(.right)])
        XCTAssertNil(s.active)
    }

    func testSlideDownTheLeftEdgeGoesNegative() {
        let s = EdgeSlider()
        let ev = slide(s, from: (0.03, 0.8), to: (0.03, 0.3))
        let steps = ev.compactMap { if case .step(.left, let n) = $0 { return n } else { return nil } }
        XCTAssertFalse(steps.isEmpty)
        XCTAssertTrue(steps.allSatisfy { $0 == -1 })
    }

    func testBottomEdgeSlidesSideways() {
        let s = EdgeSlider()
        let ev = slide(s, from: (0.3, 0.03), to: (0.7, 0.03))
        XCTAssertEqual(ev.first, .began(.bottom))
        XCTAssertTrue(ev.contains(.step(.bottom, 1)))
    }

    func testMovingInwardFromTheEdgeIsNormalPointerUse() {
        let s = EdgeSlider()
        // Começa na borda direita mas vai para o meio: é só mover o cursor.
        XCTAssertTrue(slide(s, from: (0.96, 0.5), to: (0.5, 0.55)).isEmpty)
        XCTAssertNil(s.active)
    }

    func testFingerThatStartsInTheMiddleNeverEngages() {
        let s = EdgeSlider()
        // Começa no meio e chega à borda, depois desliza nela: continua sendo uso normal.
        var ev = slide(s, from: (0.5, 0.5), to: (0.97, 0.5))
        ev += slide(s, from: (0.97, 0.5), to: (0.97, 0.9))
        XCTAssertTrue(ev.isEmpty)
    }

    func testTwoFingersCancel() {
        let s = EdgeSlider()
        _ = slide(s, from: (0.96, 0.2), to: (0.96, 0.6))
        XCTAssertEqual(s.active, .right)
        XCTAssertEqual(s.update([TouchPoint(id: 1, x: 0.96, y: 0.6), TouchPoint(id: 2, x: 0.5, y: 0.5)]), [.ended(.right)])
    }

    func testDisabledEdgeIsIgnored() {
        let s = EdgeSlider()
        s.isEnabled = { $0 != .left }
        XCTAssertTrue(slide(s, from: (0.03, 0.2), to: (0.03, 0.8)).isEmpty)
    }

    func testTapAtTheEdgeDoesNothing() {
        let s = EdgeSlider()
        XCTAssertTrue(s.update([TouchPoint(id: 7, x: 0.97, y: 0.5)]).isEmpty)
        XCTAssertTrue(s.update([TouchPoint(id: 7, x: 0.971, y: 0.505)]).isEmpty)
        XCTAssertTrue(s.update([]).isEmpty)
    }

    func testCornerPicksNearestEdge() {
        let s = EdgeSlider()
        XCTAssertEqual(s.edge(at: 0.02, 0.06), .left)
        XCTAssertEqual(s.edge(at: 0.07, 0.01), .bottom)
        XCTAssertNil(s.edge(at: 0.5, 0.5))
    }
}

final class StarPromptScheduleTests: XCTestCase {
    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private func day(_ d: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h))!
    }

    func testNeverOnTheFirstDay() {
        var s = StarPromptSchedule()
        XCTAssertFalse(s.isDue(now: day(1, 9), calendar: cal))   // só começa a contar
        XCTAssertEqual(s.firstSeen, day(1, 9))
        XCTAssertFalse(s.isDue(now: day(1, 23), calendar: cal))
        XCTAssertTrue(s.isDue(now: day(2), calendar: cal))
    }

    func testNotNowWaitsThirtyDaysThreeTimesInAll() {
        var s = StarPromptSchedule(firstSeen: day(1))
        XCTAssertTrue(s.isDue(now: day(2, 10), calendar: cal))
        s.shown(now: day(2, 10))
        s.answered(.notNow)
        XCTAssertFalse(s.isDue(now: day(3), calendar: cal))
        XCTAssertFalse(s.isDue(now: day(32, 9), calendar: cal))
        XCTAssertTrue(s.isDue(now: day(32, 10), calendar: cal))
        s.shown(now: day(32))
        s.shown(now: day(62))
        XCTAssertFalse(s.isDue(now: day(400), calendar: cal))
    }

    func testEarlierVersionsDidNotCount() {
        func times(_ saved: Int?, _ last: Date?) -> Int {
            StarPromptSchedule.timesShown(saved: saved, firstSeen: day(1), lastShown: last, calendar: cal)
        }
        XCTAssertEqual(times(nil, nil), 0)
        XCTAssertEqual(times(nil, day(2)), 1)
        XCTAssertEqual(times(nil, day(6)), 5)
        XCTAssertEqual(times(2, day(60)), 2)
    }

    func testStarOrAlreadyDidStopsForGood() {
        for answer in [StarPromptSchedule.Answer.star, .alreadyDid] {
            var s = StarPromptSchedule(firstSeen: day(1))
            s.shown(now: day(2))
            s.answered(answer)
            XCTAssertFalse(s.isDue(now: day(20), calendar: cal))
        }
    }
}
