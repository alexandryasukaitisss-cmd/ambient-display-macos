@preconcurrency import AVFoundation
import AmbientDisplayCore
import CoreImage
import Foundation

final class AmbientCameraSampler: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "io.github.ambientdisplay.Camera")
    private let context = CIContext(options: [.workingColorSpace: NSNull()])
    private var session: AVCaptureSession?
    private var continuation: CheckedContinuation<AmbientSample, Error>?
    private var didResume = false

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

    func captureOnce(timeout: TimeInterval = 4) async throws -> AmbientSample {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.startBurst(continuation: continuation, timeout: timeout)
            }
        }
    }

    func stop() {
        queue.async {
            self.stopSession()
            self.resumeIfNeeded(with: .failure(SamplerError.cancelled))
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !didResume,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let sample = makeSample(from: buffer, capturedAt: Date())
        else {
            return
        }

        stopSession()
        resumeIfNeeded(with: .success(sample))
    }

    private func startBurst(
        continuation: CheckedContinuation<AmbientSample, Error>,
        timeout: TimeInterval
    ) {
        stopSession()
        self.continuation = continuation
        didResume = false

        do {
            let session = AVCaptureSession()
            let output = AVCaptureVideoDataOutput()
            session.beginConfiguration()
            session.sessionPreset = .low

            guard let device = AVCaptureDevice.default(for: .video) else {
                session.commitConfiguration()
                resumeIfNeeded(with: .failure(SamplerError.noCamera))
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
            session.startRunning()

            queue.asyncAfter(deadline: .now() + timeout) {
                if !self.didResume {
                    self.stopSession()
                    self.resumeIfNeeded(with: .failure(SamplerError.timeout))
                }
            }
        } catch {
            stopSession()
            resumeIfNeeded(with: .failure(error))
        }
    }

    private func stopSession() {
        if let session, session.isRunning {
            session.stopRunning()
        }
        session = nil
    }

    private func resumeIfNeeded(with result: Result<AmbientSample, Error>) {
        guard !didResume, let continuation else { return }
        didResume = true
        self.continuation = nil
        continuation.resume(with: result)
    }

    private func makeSample(from buffer: CVPixelBuffer, capturedAt: Date) -> AmbientSample? {
        let image = CIImage(cvPixelBuffer: buffer)
        let extent = image.extent
        let crop = extent.insetBy(dx: extent.width * 0.25, dy: extent.height * 0.2)
        let filter = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: image.cropped(to: crop),
                kCIInputExtentKey: CIVector(cgRect: crop)
            ]
        )

        guard let outputImage = filter?.outputImage else {
            return nil
        }

        var pixels = [UInt8](repeating: 0, count: 4)
        context.render(
            outputImage,
            toBitmap: &pixels,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )

        let red = Double(pixels[0]) / 255.0
        let green = Double(pixels[1]) / 255.0
        let blue = Double(pixels[2]) / 255.0
        let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue

        return AmbientSample(
            luminance: luminance,
            red: red,
            green: green,
            blue: blue,
            capturedAt: capturedAt
        )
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
