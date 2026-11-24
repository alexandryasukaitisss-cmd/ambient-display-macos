import AmbientDisplayCore
import AppKit
import Combine
import Foundation

@MainActor
final class AmbientDisplayController: ObservableObject {
    @Published var settings = AmbientSettings()
    @Published private(set) var snapshot = AppSnapshot()

    private let camera = AmbientCameraSampler()
    private let betterDisplay = BetterDisplayClient()
    private var smoothedLuminance: Double?
    private var isStarted = false
    private var isApplying = false
    private var isApplyingHDR = false
    private var isSystemSleeping = false
    private var shouldResumeAfterWake = false
    private var samplingTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []

    init() {
        settings.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        bindSleepWakeNotifications()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        snapshot.isRunning = settings.enabled
        snapshot.statusMessage = settings.enabled ? "Starting" : "Paused"

        Task {
            await configureCamera()
            await refreshDisplayState()
        }
    }

    func setEnabled(_ enabled: Bool) {
        settings.enabled = enabled
        snapshot.isRunning = enabled && !isSystemSleeping
        snapshot.statusMessage = enabled ? (isSystemSleeping ? "Paused for sleep" : "Running") : "Paused"

        if enabled, !isSystemSleeping {
            Task {
                await configureCamera()
                await refreshDisplayState()
            }
        } else if enabled {
            shouldResumeAfterWake = true
        } else {
            shouldResumeAfterWake = false
            stopSampling(status: "Paused")
        }
    }

    func recalibrate() {
        Task {
            await refreshDisplayState(resetBase: true)
        }
    }

    func updateSampleInterval(_ interval: Double) {
        settings.sampleInterval = interval
    }

    private func configureCamera() async {
        guard !isSystemSleeping else {
            snapshot.statusMessage = "Paused for sleep"
            return
        }

        snapshot.cameraStatus = .requesting
        let status = await camera.requestAccess()
        snapshot.cameraStatus = status

        guard status == .ready else {
            snapshot.statusMessage = "Camera unavailable"
            return
        }

        if settings.enabled {
            startSamplingLoop()
        }
        snapshot.statusMessage = settings.enabled ? "Waiting" : "Paused"
    }

    private func startSamplingLoop() {
        guard samplingTask == nil, !isSystemSleeping else { return }

        samplingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.captureSingleSample()

                let seconds = UInt64(max(5, self.settings.sampleInterval) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: seconds)
            }
        }
    }

    private func captureSingleSample() async {
        guard settings.enabled, !isSystemSleeping else { return }

        snapshot.statusMessage = "Sampling"
        do {
            let sample = try await camera.captureOnce()
            handle(sample)
        } catch {
            if settings.enabled, !isSystemSleeping {
                snapshot.cameraStatus = .failed(error.localizedDescription)
                snapshot.statusMessage = "Sample failed"
            }
        }
    }

    private func refreshDisplayState(resetBase: Bool = false) async {
        do {
            let value = try betterDisplay.readBrightness(displayName: settings.displayName)
            snapshot.currentBrightness = value
            if snapshot.baseBrightness == nil || resetBase {
                snapshot.baseBrightness = value
            }
            snapshot.hdrEnabled = try? betterDisplay.readHDR(displayName: settings.displayName)
            snapshot.displayStatus = .ready
            if !settings.enabled {
                snapshot.statusMessage = "Paused"
            }
        } catch {
            snapshot.displayStatus = .unavailable(error.localizedDescription)
            snapshot.statusMessage = "Display unavailable"
        }
    }

    private func handle(_ sample: AmbientSample) {
        snapshot.sample = sample

        let smoothed = BrightnessCurve.smoothLuminance(previous: smoothedLuminance, sample: sample.luminance)
        smoothedLuminance = smoothed

        guard settings.enabled, !isSystemSleeping else {
            snapshot.statusMessage = "Paused"
            return
        }

        guard snapshot.displayStatus == .ready else {
            Task { await refreshDisplayState() }
            return
        }

        let target = BrightnessCurve.targetBrightness(
            luminance: smoothed,
            currentBrightness: snapshot.currentBrightness,
            baseBrightness: snapshot.baseBrightness,
            maxDelta: settings.maxDelta,
            isEveningOrNight: isEveningOrNight
        )
        snapshot.targetBrightness = target
        applyBrightnessIfNeeded(target)
        applyColorTemperatureIfAllowed(sample.estimatedKelvin)
        applyHDRIfAllowed(luminance: smoothed, targetBrightness: target)
    }

    private func applyBrightnessIfNeeded(_ target: Int) {
        guard !isApplying, !isSystemSleeping else { return }

        let last = snapshot.lastAppliedBrightness ?? snapshot.currentBrightness ?? snapshot.baseBrightness
        guard let boundedTarget = BrightnessCurve.boundedStep(from: last, to: target) else {
            snapshot.statusMessage = "Stable \(target)%"
            return
        }

        isApplying = true
        Task {
            defer { isApplying = false }
            do {
                try betterDisplay.setBrightness(boundedTarget, displayName: settings.displayName)
                snapshot.currentBrightness = boundedTarget
                snapshot.lastAppliedBrightness = boundedTarget
                snapshot.statusMessage = "Brightness \(boundedTarget)%"
            } catch {
                snapshot.displayStatus = .unavailable(error.localizedDescription)
                snapshot.statusMessage = "Apply failed"
            }
        }
    }

    private func applyColorTemperatureIfAllowed(_ kelvin: Int) {
        guard settings.applyColorTemperature, !isSystemSleeping else { return }
        let conservativeKelvin = clamp(kelvin, 5400, 7000)

        Task {
            do {
                try betterDisplay.setTemperature(conservativeKelvin, displayName: settings.displayName)
            } catch {
                settings.applyColorTemperature = false
            }
        }
    }

    private func applyHDRIfAllowed(luminance: Double, targetBrightness: Int) {
        guard !isApplyingHDR, !isSystemSleeping else { return }

        guard settings.allowHDRInBrightLight, snapshot.hdrAvailable else {
            if snapshot.hdrEnabled == true {
                setHDR(false, reason: "HDR off")
            }
            return
        }

        let shouldEnable = !isEveningOrNight && luminance >= 0.88 && targetBrightness >= 96
        let shouldDisable = isEveningOrNight || luminance <= 0.74 || targetBrightness <= 88
        let currentlyEnabled = snapshot.hdrEnabled ?? false

        if shouldEnable, !currentlyEnabled {
            setHDR(true, reason: "HDR bright")
        } else if shouldDisable, currentlyEnabled {
            setHDR(false, reason: "HDR off")
        }
    }

    private func setHDR(_ enabled: Bool, reason: String) {
        isApplyingHDR = true
        Task {
            defer { isApplyingHDR = false }
            do {
                try betterDisplay.setHDR(enabled, displayName: settings.displayName)
                snapshot.hdrEnabled = enabled
                snapshot.statusMessage = reason
            } catch {
                snapshot.hdrAvailable = false
                snapshot.hdrEnabled = false
                settings.allowHDRInBrightLight = false
                snapshot.statusMessage = "HDR unavailable"
            }
        }
    }

    private var isEveningOrNight: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return BrightnessCurve.isEveningOrNight(hour: hour)
    }

    private func bindSleepWakeNotifications() {
        let center = NSWorkspace.shared.notificationCenter

        center.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in
                self?.handleWillSleep()
            }
            .store(in: &cancellables)

        center.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                self?.handleDidWake()
            }
            .store(in: &cancellables)
    }

    private func handleWillSleep() {
        isSystemSleeping = true
        shouldResumeAfterWake = settings.enabled
        snapshot.isSystemSleeping = true
        snapshot.isRunning = false
        stopSampling(status: "Sleeping")
    }

    private func handleDidWake() {
        isSystemSleeping = false
        let shouldResume = shouldResumeAfterWake
        shouldResumeAfterWake = false
        snapshot.isSystemSleeping = false
        snapshot.isRunning = settings.enabled

        guard shouldResume, settings.enabled else {
            snapshot.statusMessage = "Paused"
            return
        }

        snapshot.statusMessage = "Waking"
        Task {
            await configureCamera()
            await refreshDisplayState()
        }
    }

    private func stopSampling(status: String) {
        samplingTask?.cancel()
        samplingTask = nil
        camera.stop()
        snapshot.statusMessage = status
    }
}
