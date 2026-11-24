import Foundation

public enum BrightnessCurve {
    /// Asymmetric EMA smoothing: dims faster than it brightens to protect eyes when room lights turn off.
    public static func smoothLuminance(previous: Double?, sample: Double) -> Double {
        let clampedSample = clamp(sample, 0.0, 1.0)
        guard let previous else { return clampedSample }
        let alpha = clampedSample < previous ? 0.38 : 0.22
        return previous * (1.0 - alpha) + clampedSample * alpha
    }

    /// Computes a gentle, eye-friendly DDC brightness target (28...100) from smoothed ambient luminance.
    public static func targetBrightness(
        luminance: Double,
        currentBrightness: Int?,
        baseBrightness: Int?,
        maxDelta: Double,
        isEveningOrNight: Bool
    ) -> Int {
        let ambient = clamp((luminance - 0.10) / 0.78, 0.0, 1.0)
        let curve = pow(ambient, 1.45)
        let eyeComfortTarget = 30.0 + curve * 70.0
        let current = Double(currentBrightness ?? baseBrightness ?? 70)
        let maxAllowed = max(55.0, Double(baseBrightness ?? 95))
        let lowLightCap = 62.0

        let daytimeIndoorCap: Double
        if ambient < 0.55 {
            daytimeIndoorCap = 72.0
        } else if ambient < 0.72 {
            daytimeIndoorCap = 85.0
        } else if ambient < 0.86 {
            daytimeIndoorCap = 94.0
        } else {
            daytimeIndoorCap = 100.0
        }

        let timeCap = isEveningOrNight ? 58.0 : daytimeIndoorCap
        let cappedTarget = ambient < 0.42 ? min(eyeComfortTarget, lowLightCap) : eyeComfortTarget
        let adaptiveTarget = min(cappedTarget, timeCap, maxAllowed)

        if current >= 90, adaptiveTarget < current {
            return Int(clamp(adaptiveTarget.rounded(), 28, 100))
        }

        let influence = clamp(maxDelta / 16.0, 0.65, 1.0)
        let blended = current + (adaptiveTarget - current) * influence
        return Int(clamp(blended.rounded(), 28, 100))
    }

    /// Applies deadband (< 2%) and per-cycle step limits (-10 down / +6 up) to avoid visible screen jumps.
    public static func boundedStep(from current: Int?, to target: Int) -> Int? {
        let clampedTarget = clamp(target, 0, 100)
        guard let current else { return clampedTarget }
        if abs(current - clampedTarget) < 2 {
            return nil
        }
        return clamp(current + clamp(clampedTarget - current, -10, 6), 0, 100)
    }

    public static func isEveningOrNight(hour: Int) -> Bool {
        hour >= 18 || hour < 8
    }
}
