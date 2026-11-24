import Foundation

public enum BetterDisplayParser {
    public static func displaySelectorFlag(displayName: String) -> String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "-external" : "-namelike=\(trimmed)"
    }

    public static func readBrightnessArguments(displayName: String) -> [String] {
        ["get", displaySelectorFlag(displayName: displayName), "-feature=ddc", "-vcp=luminance", "-value", "-max"]
    }

    public static func setBrightnessArguments(_ value: Int, displayName: String) -> [String] {
        let clamped = clamp(value, 0, 100)
        return ["set", displaySelectorFlag(displayName: displayName), "-feature=ddc", "-vcp=luminance", "-value=\(clamped)"]
    }

    public static func setTemperatureArguments(_ kelvin: Int, displayName: String) -> [String] {
        ["set", displaySelectorFlag(displayName: displayName), "-colortemp=\(kelvin)"]
    }

    public static func setHDRArguments(_ enabled: Bool, displayName: String) -> [String] {
        ["set", displaySelectorFlag(displayName: displayName), "-hdr=\(enabled ? "on" : "off")"]
    }

    public static func readHDRArguments(displayName: String) -> [String] {
        ["get", displaySelectorFlag(displayName: displayName), "-hdr"]
    }

    public static func parseValueAndMax(_ output: String) -> (value: Int, max: Int)? {
        let parts = output
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }

        guard let first = parts.first,
              let value = Int(first),
              value >= 0 else {
            return nil
        }

        let maxValue = parts.dropFirst().first.flatMap(Int.init) ?? 100
        guard maxValue > 0 else { return nil }
        let normalized = maxValue == 100
            ? value
            : Int((Double(value) / Double(maxValue) * 100.0).rounded())
        return (clamp(normalized, 0, 100), maxValue)
    }

    public static func parseBooleanFlag(_ output: String) -> Bool {
        let normalized = output.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized == "on" || normalized == "1" || normalized == "true" || normalized == "yes"
    }
}

public struct BetterDisplayClient: Sendable {
    public enum ClientError: LocalizedError, Equatable {
        case binaryMissing
        case commandFailed(String)
        case invalidOutput(String)

        public var errorDescription: String? {
            switch self {
            case .binaryMissing:
                return "BetterDisplay is not installed in /Applications."
            case .commandFailed(let message):
                return message
            case .invalidOutput(let output):
                return "Unexpected BetterDisplay output: \(output)"
            }
        }
    }

    public let binaryURL: URL

    public init(binaryURL: URL = URL(fileURLWithPath: "/Applications/BetterDisplay.app/Contents/MacOS/BetterDisplay")) {
        self.binaryURL = binaryURL
    }

    public func readBrightness(displayName: String) throws -> Int {
        let output = try run(BetterDisplayParser.readBrightnessArguments(displayName: displayName))
        guard let parsed = BetterDisplayParser.parseValueAndMax(output) else {
            throw ClientError.invalidOutput(output)
        }
        return clamp(parsed.value, 0, 100)
    }

    public func setBrightness(_ value: Int, displayName: String) throws {
        _ = try run(BetterDisplayParser.setBrightnessArguments(value, displayName: displayName))
    }

    public func setTemperature(_ kelvin: Int, displayName: String) throws {
        _ = try run(BetterDisplayParser.setTemperatureArguments(kelvin, displayName: displayName))
    }

    public func setHDR(_ enabled: Bool, displayName: String) throws {
        _ = try run(BetterDisplayParser.setHDRArguments(enabled, displayName: displayName))
    }

    public func readHDR(displayName: String) throws -> Bool {
        let output = try run(BetterDisplayParser.readHDRArguments(displayName: displayName))
        return BetterDisplayParser.parseBooleanFlag(output)
    }

    private func run(_ arguments: [String]) throws -> String {
        guard FileManager.default.isExecutableFile(atPath: binaryURL.path) else {
            throw ClientError.binaryMissing
        }

        let process = Process()
        process.executableURL = binaryURL
        process.arguments = arguments

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let output = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let error = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            let message = (error.isEmpty ? output : error).trimmingCharacters(in: .whitespacesAndNewlines)
            throw ClientError.commandFailed(message.isEmpty ? "BetterDisplay command failed." : message)
        }

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
