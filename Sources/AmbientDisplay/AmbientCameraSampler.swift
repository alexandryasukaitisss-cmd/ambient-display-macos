@preconcurrency import AVFoundation
import AmbientDisplayCore
import CoreImage
import Foundation

final class AmbientCameraSampler: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private enum CaptureRequest {
        case single(roi: NormalizedROI, continuation: CheckedContinuation<AmbientSample, Error>)
        case grid3x3(continuation: CheckedContinuation<(grid: [Double], exposureLocked: Bool), Error>)
    }

    private let queue = DispatchQueue(label: "io.github.ambientdisplay.Camera")
    private let context = CIContext(options: [.workingColorSpace: NSNull()])
    private var session: AVCaptureSession?
    private var activeDevice: AVCaptureDevice?
    private var activeRequest: CaptureRequest?
    private var didResume = false
    private var exposureWasLocked = false

    @MainActor
    func requestAccess() async -> CameraStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .ready
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .ready : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .failed("Unknown camera authorization status.")
        }
    }

    func captureOnce(roi: NormalizedROI = .defaultCenter, timeout: TimeInterval = 4) async throws -> AmbientSample {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.startBurst(request: .single(roi: roi, continuation: continuation), lockExposure: false, timeout: timeout)
            }
        }
    }

    /// Captures 3x3 luminance grid from one camera frame for self-glare calibration.
    /// Locks camera exposure when supported; never persists any camera frames.
    func captureGrid3x3(lockExposure: Bool, timeout: TimeInterval = 4) async throws -> (grid: [Double], exposureLocked: Bool) {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.startBurst(request: .grid3x3(continuation: continuation), lockExposure: lockExposure, timeout: timeout)
            }
        }
    }

    func stop() {
        queue.async {
            self.stopSession()
            self.failIfNeeded(SamplerError.cancelled)
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !didResume,
              let request = activeRequest,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer)
        else { return }

        switch request {
        case let .single(roi, continuation):
            guard let sample = makeSample(from: buffer, roi: roi, capturedAt: Date()) else { return }
            stopSession()
            didResume = true
            activeRequest = nil
            continuation.resume(returning: sample)
        case let .grid3x3(continuation):
            guard let grid = makeGrid3x3(from: buffer) else { return }
            let locked = exposureWasLocked
            stopSession()
            didResume = true
            activeRequest = nil
            continuation.resume(returning: (grid, locked))
        }
    }

    private func startBurst(request: CaptureRequest, lockExposure: Bool, timeout: TimeInterval) {
        stopSession()
        activeRequest = request
        didResume = false
        exposureWasLocked = false

        do {
            let session = AVCaptureSession()
            let output = AVCaptureVideoDataOutput()
            session.beginConfiguration()
            session.sessionPreset = .low

            guard let device = AVCaptureDevice.default(for: .video) else {
                session.commitConfiguration()
                failIfNeeded(SamplerError.noCamera)
                return
            }

            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }

            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) {
                session.addOutput(output)
            }

            session.commitConfiguration()
            self.session = session
            self.activeDevice = device

            if lockExposure, device.isExposureModeSupported(.locked) {
                do {
                    try device.lockForConfiguration()
                    device.exposureMode = .locked
                    device.unlockForConfiguration()
                    exposureWasLocked = true
                } catch {
                    exposureWasLocked = false
                }
            }

            session.startRunning()

            queue.asyncAfter(deadline: .now() + timeout) {
                if !self.didResume {
                    self.stopSession()
                    self.failIfNeeded(SamplerError.timeout)
                }
            }
        } catch {
            stopSession()
            failIfNeeded(error)
        }
    }

    private func stopSession() {
        if let device = activeDevice, exposureWasLocked, device.isExposureModeSupported(.continuousAutoExposure) {
            do {
                try device.lockForConfiguration()
                device.exposureMode = .continuousAutoExposure
                device.unlockForConfiguration()
            } catch {}
        }
        exposureWasLocked = false
        activeDevice = nil
        if let session, session.isRunning {
            session.stopRunning()
        }
        session = nil
    }

    private func failIfNeeded(_ error: Error) {
        guard !didResume, let request = activeRequest else { return }
        didResume = true
        activeRequest = nil
        switch request {
        case let .single(_, continuation):
            continuation.resume(throwing: error)
        case let .grid3x3(continuation):
            continuation.resume(throwing: error)
        }
    }

    private func makeSample(from buffer: CVPixelBuffer, roi: NormalizedROI, capturedAt: Date) -> AmbientSample? {
        let image = CIImage(cvPixelBuffer: buffer)
        let extent = image.extent
        let crop = CGRect(
            x: extent.minX + extent.width * roi.x,
            y: extent.minY + extent.height * roi.y,
            width: max(2, extent.width * roi.width),
            height: max(2, extent.height * roi.height)
        ).intersection(extent)
        guard !crop.isNull, let (r, g, b) = averageRGB(of: image, in: crop) else { return nil }
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return AmbientSample(luminance: luminance, red: r, green: g, blue: b, capturedAt: capturedAt)
    }

    private func makeGrid3x3(from buffer: CVPixelBuffer) -> [Double]? {
        let image = CIImage(cvPixelBuffer: buffer)
        let extent = image.extent
        guard extent.width >= 9, extent.height >= 9 else { return nil }
        var values: [Double] = []
        values.reserveCapacity(9)
        for row in 0..<3 {
            for col in 0..<3 {
                let roi = NormalizedROI.grid3x3(column: col, row: row)
                let crop = CGRect(
                    x: extent.minX + extent.width * roi.x,
                    y: extent.minY + extent.height * roi.y,
                    width: max(2, extent.width * roi.width),
                    height: max(2, extent.height * roi.height)
                ).intersection(extent)
                guard !crop.isNull, let (r, g, b) = averageRGB(of: image, in: crop) else { return nil }
                values.append(0.2126 * r + 0.7152 * g + 0.0722 * b)
            }
        }
        return values
    }

    private func averageRGB(of image: CIImage, in crop: CGRect) -> (Double, Double, Double)? {
        let filter = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: image.cropped(to: crop),
                kCIInputExtentKey: CIVector(cgRect: crop)
            ]
        )
        guard let outputImage = filter?.outputImage else { return nil }
        var pixels = [UInt8](repeating: 0, count: 4)
        context.render(
            outputImage,
            toBitmap: &pixels,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        return (Double(pixels[0]) / 255.0, Double(pixels[1]) / 255.0, Double(pixels[2]) / 255.0)
    }
}

enum SamplerError: LocalizedError {
    case noCamera
    case timeout
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noCamera:
            return "No camera is available."
        case .timeout:
            return "Camera sample timed out."
        case .cancelled:
            return "Camera sampling was cancelled."
        }
    }
}
