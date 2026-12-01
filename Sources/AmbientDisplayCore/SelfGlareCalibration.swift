import Foundation

public struct NormalizedROI: Equatable, Codable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let gridColumn: Int?
    public let gridRow: Int?

    public init(x: Double, y: Double, width: Double, height: Double, gridColumn: Int? = nil, gridRow: Int? = nil) {
        self.x = clamp(x, 0.0, 0.95)
        self.y = clamp(y, 0.0, 0.95)
        self.width = clamp(width, 0.05, 1.0 - self.x)
        self.height = clamp(height, 0.05, 1.0 - self.y)
        self.gridColumn = gridColumn
        self.gridRow = gridRow
    }

    public static let defaultCenter = NormalizedROI(x: 0.25, y: 0.20, width: 0.50, height: 0.60, gridColumn: 1, gridRow: 1)

    public static func grid3x3(column: Int, row: Int) -> NormalizedROI {
        let c = clamp(column, 0, 2)
        let r = clamp(row, 0, 2)
        return NormalizedROI(
            x: Double(c) / 3.0,
            y: Double(r) / 3.0,
            width: 1.0 / 3.0,
            height: 1.0 / 3.0,
            gridColumn: c,
            gridRow: r
        )
    }
}

public enum SelfGlareOutcomeKind: String, Equatable, Codable, Sendable {
    case clean
    case reducedGlare
    case ambiguous
}

public struct SelfGlareCalibrationRecord: Equatable, Codable, Sendable {
    public let calibratedAt: Date
    public let outcome: SelfGlareOutcomeKind
    public let recommendedROI: NormalizedROI
    public let bestGlareDelta: Double
    public let centerGlareDelta: Double
    public let noiseFloor: Double
    public let exposureLocked: Bool
    public let noteCode: String?

    public init(
        calibratedAt: Date,
        outcome: SelfGlareOutcomeKind,
        recommendedROI: NormalizedROI,
        bestGlareDelta: Double,
        centerGlareDelta: Double,
        noiseFloor: Double,
        exposureLocked: Bool,
        noteCode: String? = nil
    ) {
        self.calibratedAt = calibratedAt
        self.outcome = outcome
        self.recommendedROI = recommendedROI
        self.bestGlareDelta = bestGlareDelta
        self.centerGlareDelta = centerGlareDelta
        self.noiseFloor = noiseFloor
        self.exposureLocked = exposureLocked
        self.noteCode = noteCode
    }
}

public enum SelfGlareAnalyzer {
    /// Evaluates a 3x3 grid of webcam luminance samples across steady-dark frames and bright-patch frames.
    /// Rejects pitch-black/occluded corners (which ignore the screen only because they also ignore room light),
    /// compares screen-induced delta against steady-state sensor noise, and picks the cleanest live ROI.
    public static func evaluate(
        darkFrames: [[Double]],
        brightFrames: [[Double]],
        exposureLocked: Bool,
        now: Date = Date()
    ) -> SelfGlareCalibrationRecord {
        guard !darkFrames.isEmpty, !brightFrames.isEmpty,
              darkFrames.allSatisfy({ $0.count == 9 }),
              brightFrames.allSatisfy({ $0.count == 9 })
        else {
            return SelfGlareCalibrationRecord(
                calibratedAt: now,
                outcome: .ambiguous,
                recommendedROI: .defaultCenter,
                bestGlareDelta: 0,
                centerGlareDelta: 0,
                noiseFloor: 0,
                exposureLocked: exposureLocked,
                noteCode: "insufficient_samples"
            )
        }

        struct ZoneScore {
            let index: Int
            let col: Int
            let row: Int
            let meanDark: Double
            let meanBright: Double
            let glareDelta: Double
            let noise: Double
            let effectiveGlare: Double
            let isAlive: Bool
        }

        var zones: [ZoneScore] = []
        for idx in 0..<9 {
            let darkVals = darkFrames.map { $0[idx] }
            let brightVals = brightFrames.map { $0[idx] }
            let meanDark = darkVals.reduce(0, +) / Double(darkVals.count)
            let meanBright = brightVals.reduce(0, +) / Double(brightVals.count)
            let glareDelta = abs(meanBright - meanDark)

            let darkSpread = (darkVals.max() ?? meanDark) - (darkVals.min() ?? meanDark)
            let brightSpread = (brightVals.max() ?? meanBright) - (brightVals.min() ?? meanBright)
            let noise = max(darkSpread, brightSpread)

            // Reject pitch-black/covered corners AND saturated clipped highlights:
            // a valid ambient zone must respond to room light (0.045...0.95).
            let isAlive = max(meanDark, meanBright) >= 0.045 && min(meanDark, meanBright) <= 0.95
            let effectiveGlare = max(0.0, glareDelta - noise * 0.5)

            zones.append(ZoneScore(
                index: idx,
                col: idx % 3,
                row: idx / 3,
                meanDark: meanDark,
                meanBright: meanBright,
                glareDelta: glareDelta,
                noise: noise,
                effectiveGlare: effectiveGlare,
                isAlive: isAlive
            ))
        }

        let center = zones[4]
        let aliveZones = zones.filter(\.isAlive)
        guard let best = aliveZones.min(by: { lhs, rhs in
            if abs(lhs.effectiveGlare - rhs.effectiveGlare) > 0.008 {
                return lhs.effectiveGlare < rhs.effectiveGlare
            }
            // Tie-breaker: prefer mid-range room luminance (away from clipped extremes).
            let lhsMid = abs(lhs.meanDark - 0.45)
            let rhsMid = abs(rhs.meanDark - 0.45)
            return lhsMid < rhsMid
        }) else {
            return SelfGlareCalibrationRecord(
                calibratedAt: now,
                outcome: .ambiguous,
                recommendedROI: .defaultCenter,
                bestGlareDelta: center.glareDelta,
                centerGlareDelta: center.glareDelta,
                noiseFloor: center.noise,
                exposureLocked: exposureLocked,
                noteCode: "no_live_zone"
            )
        }

        let bestROI = NormalizedROI.grid3x3(column: best.col, row: best.row)

        // If noise is huge or even the calmest live zone bleeds > 14% from the display, warn honestly.
        if best.noise > 0.10 {
            return SelfGlareCalibrationRecord(
                calibratedAt: now,
                outcome: .ambiguous,
                recommendedROI: .defaultCenter,
                bestGlareDelta: best.glareDelta,
                centerGlareDelta: center.glareDelta,
                noiseFloor: best.noise,
                exposureLocked: exposureLocked,
                noteCode: "unstable_room_or_ae"
            )
        }

        if best.effectiveGlare > 0.14 {
            return SelfGlareCalibrationRecord(
                calibratedAt: now,
                outcome: .ambiguous,
                recommendedROI: bestROI,
                bestGlareDelta: best.glareDelta,
                centerGlareDelta: center.glareDelta,
                noiseFloor: best.noise,
                exposureLocked: exposureLocked,
                noteCode: "high_glare_everywhere"
            )
        }

        let outcome: SelfGlareOutcomeKind
        if center.glareDelta - best.glareDelta >= 0.025 && best.index != center.index {
            outcome = .reducedGlare
        } else {
            outcome = .clean
        }

        return SelfGlareCalibrationRecord(
            calibratedAt: now,
            outcome: outcome,
            recommendedROI: bestROI,
            bestGlareDelta: best.glareDelta,
            centerGlareDelta: center.glareDelta,
            noiseFloor: best.noise,
            exposureLocked: exposureLocked,
            noteCode: exposureLocked ? nil : "auto_exposure_unlocked"
        )
    }
}
