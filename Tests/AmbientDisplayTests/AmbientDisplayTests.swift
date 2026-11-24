import AmbientDisplayCore
import Foundation
import Testing

@Test func estimatesColorTemperatureSafely() {
    let neutral = AmbientSample(luminance: 0.5, red: 0.5, green: 0.5, blue: 0.5, capturedAt: .now)
    #expect(neutral.estimatedKelvin == 6500)

    let warm = AmbientSample(luminance: 0.5, red: 0.8, green: 0.5, blue: 0.2, capturedAt: .now)
    #expect(warm.estimatedKelvin < 6000)

    let cool = AmbientSample(luminance: 0.5, red: 0.2, green: 0.5, blue: 0.8, capturedAt: .now)
    #expect(cool.estimatedKelvin > 7000)

    let black = AmbientSample.empty
    #expect(black.estimatedKelvin == 6500)
}

@Test func parsesBetterDisplayValueAndMaxOutputs() {
    #expect(BetterDisplayParser.parseValueAndMax("72, 100")?.value == 72)
    #expect(BetterDisplayParser.parseValueAndMax("128, 255")?.value == 50)
    #expect(BetterDisplayParser.parseValueAndMax(" 45 ")?.value == 45)
    #expect(BetterDisplayParser.parseValueAndMax("0, 100")?.value == 0)
    #expect(BetterDisplayParser.parseValueAndMax("120, 100")?.value == 100)
    #expect(BetterDisplayParser.parseValueAndMax("") == nil)
    #expect(BetterDisplayParser.parseValueAndMax("50, 0") == nil)
    #expect(BetterDisplayParser.parseValueAndMax("-5, 100") == nil)
    #expect(BetterDisplayParser.parseValueAndMax("error") == nil)
}

@Test func buildsExternalOrNamedSelectorArguments() {
    #expect(BetterDisplayParser.displaySelectorFlag(displayName: "") == "-external")
    #expect(BetterDisplayParser.displaySelectorFlag(displayName: "   ") == "-external")
    #expect(BetterDisplayParser.displaySelectorFlag(displayName: "LG UltraFine") == "-namelike=LG UltraFine")

    let readArgs = BetterDisplayParser.readBrightnessArguments(displayName: "")
    #expect(readArgs == ["get", "-external", "-feature=ddc", "-vcp=luminance", "-value", "-max"])

    let setArgs = BetterDisplayParser.setBrightnessArguments(150, displayName: "Dell")
    #expect(setArgs == ["set", "-namelike=Dell", "-feature=ddc", "-vcp=luminance", "-value=100"])
}

@Test func parsesHDRFlags() {
    for truthy in ["on", "ON", "1", "true", "Yes"] {
        #expect(BetterDisplayParser.parseBooleanFlag(truthy))
    }
    for falsy in ["off", "0", "false", "no", ""] {
        #expect(!BetterDisplayParser.parseBooleanFlag(falsy))
    }
}

@Test func smoothsLuminanceFasterWhenDimmingThanBrightening() {
    let first = BrightnessCurve.smoothLuminance(previous: nil, sample: 0.6)
    #expect(first == 0.6)

    let dimmed = BrightnessCurve.smoothLuminance(previous: 0.6, sample: 0.2)
    let brightened = BrightnessCurve.smoothLuminance(previous: 0.2, sample: 0.6)
    #expect(abs(dimmed - 0.6) > abs(brightened - 0.2))
}

@Test func capsBrightnessInEveningAndLowLight() {
    let nightBright = BrightnessCurve.targetBrightness(
        luminance: 0.9,
        currentBrightness: 70,
        baseBrightness: 90,
        maxDelta: 16,
        isEveningOrNight: true
    )
    #expect(nightBright <= 58)

    let dayBright = BrightnessCurve.targetBrightness(
        luminance: 0.95,
        currentBrightness: 70,
        baseBrightness: 95,
        maxDelta: 16,
        isEveningOrNight: false
    )
    #expect(dayBright >= 90)

    let darkRoom = BrightnessCurve.targetBrightness(
        luminance: 0.05,
        currentBrightness: 70,
        baseBrightness: 90,
        maxDelta: 16,
        isEveningOrNight: false
    )
    #expect(darkRoom <= 35)
}

@Test func enforcesDeadbandAndAsymmetricStepLimits() {
    // Within deadband (< 2%)
    #expect(BrightnessCurve.boundedStep(from: 60, to: 61) == nil)
    #expect(BrightnessCurve.boundedStep(from: 60, to: 59) == nil)

    // Large drop capped at -10 per sample
    #expect(BrightnessCurve.boundedStep(from: 80, to: 40) == 70)

    // Large rise capped at +6 per sample
    #expect(BrightnessCurve.boundedStep(from: 40, to: 85) == 46)

    // No previous reading applies target directly
    #expect(BrightnessCurve.boundedStep(from: nil, to: 55) == 55)
}

@Test func picksCorrectMenuBarSymbolForSnapshotState() {
    var snap = AppSnapshot()
    #expect(snap.menuSymbol == "pause.circle")
    snap.isRunning = true
    snap.cameraStatus = .ready
    snap.displayStatus = .ready
    #expect(snap.menuSymbol == "sun.max.fill")
    snap.cameraStatus = .denied
    #expect(snap.menuSymbol == "exclamationmark.triangle.fill")
    snap.isSystemSleeping = true
    #expect(snap.menuSymbol == "moon.zzz.fill")
}
