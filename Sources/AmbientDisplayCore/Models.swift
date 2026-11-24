import Foundation

public func clamp<T: Comparable>(_ value: T, _ lower: T, _ upper: T) -> T {
    min(max(value, lower), upper)
}

public struct AmbientSample: Equatable, Sendable {
    public var luminance: Double
    public var red: Double
    public var green: Double
    public var blue: Double
    public var capturedAt: Date

    public init(luminance: Double, red: Double, green: Double, blue: Double, capturedAt: Date) {
        self.luminance = luminance
        self.red = red
        self.green = green
        self.blue = blue
        self.capturedAt = capturedAt
    }

    public var estimatedKelvin: Int {
        // Conservative proxy: webcam auto white balance makes absolute CCT approximate.
        let warmth = max(-1.0, min(1.0, (red - blue) / max(red + blue, 0.001)))
        let kelvin = 6500.0 - warmth * 1200.0
        return Int(kelvin.rounded())
    }

    public static let empty = AmbientSample(
        luminance: 0,
        red: 0,
        green: 0,
        blue: 0,
        capturedAt: .distantPast
    )
}

public enum CameraStatus: Equatable, Sendable {
    case idle
    case requesting
    case ready
    case denied
    case failed(String)
}

public enum DisplayStatus: Equatable, Sendable {
    case unknown
    case ready
    case unavailable(String)
}

public struct AppSnapshot: Sendable {
    public var isRunning: Bool = false
    public var cameraStatus: CameraStatus = .idle
    public var displayStatus: DisplayStatus = .unknown
    public var sample: AmbientSample = .empty
    public var targetBrightness: Int?
    public var currentBrightness: Int?
    public var baseBrightness: Int?
    public var lastAppliedBrightness: Int?
    public var hdrEnabled: Bool?
    public var hdrAvailable: Bool = true
    public var statusMessage: String = "Paused"
    public var isSystemSleeping: Bool = false

    public init() {}

    public var menuSymbol: String {
        if isSystemSleeping { return "moon.zzz.fill" }
        if !isRunning { return "pause.circle" }
        switch (cameraStatus, displayStatus) {
        case (.ready, .ready):
            return "sun.max.fill"
        case (.denied, _), (_, .unavailable):
            return "exclamationmark.triangle.fill"
        default:
            return "circle.dotted"
        }
    }
}
