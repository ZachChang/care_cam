import Foundation
import AVFoundation
import Vision
import Combine

/// Fused per-frame result published to the UI / monitoring view model.
struct FrameAnalysis {
    var pose: DetectedPose?
    var humanRects: [CGRect]
}

/// Owns the single shared `AVCaptureSession` and the on-device detection pipeline
/// (pose + human rectangles, with adaptive low-light brightening in the analyzer).
///
/// One controller is shared across the app (injected via `environmentObject`) so
/// Monitor and Zone Setup use the same physical camera. The session runs whenever
/// monitoring is active or a screen has requested a preview.
///
/// Privacy: frames are analyzed in memory and discarded — never written to disk
/// or sent over the network.
final class CameraSessionController: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published private(set) var authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var latestAnalysis: FrameAnalysis?
    @Published private(set) var orientedAspect: CGFloat = 9.0 / 16.0

    var isAuthorized: Bool { authorizationStatus == .authorized }

    private let sessionQueue = DispatchQueue(label: "carecam.camera.session")
    private let videoQueue = DispatchQueue(label: "carecam.camera.video")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let analyzer = FrameAnalyzer()

    private var isConfigured = false
    private var monitoringActive = false
    private var previewRequested = false

    // videoQueue-owned
    private var processPose = false
    private var lastProcessTime: CFTimeInterval = 0
    private let minFrameInterval: CFTimeInterval = 1.0 / 8.0

    private var lowLightBoostEnabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.lowLightBoost) as? Bool ?? SettingsDefault.lowLightBoost
    }

    override init() {
        super.init()
        // One-off cleanup of data persisted by the removed empty-bed reference.
        UserDefaults.standard.removeObject(forKey: "settings.bedReferenceSignature")
    }

    // MARK: - Permission

    func refreshAuthorization() {
        authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    }

    func requestAccess(_ completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    self.authorizationStatus = granted ? .authorized : .denied
                    completion(granted)
                }
            }
        default:
            refreshAuthorization()
            completion(false)
        }
    }

    // MARK: - Lifecycle

    func startMonitoring() {
        monitoringActive = true
        videoQueue.async { self.processPose = true }
        updateRunning()
    }

    func stopMonitoring() {
        monitoringActive = false
        videoQueue.async {
            self.processPose = false
            DispatchQueue.main.async { self.latestAnalysis = nil }
        }
        updateRunning()
    }

    func startPreview() {
        previewRequested = true
        updateRunning()
    }

    func stopPreview() {
        previewRequested = false
        updateRunning()
    }

    private func updateRunning() {
        let shouldRun = monitoringActive || previewRequested
        sessionQueue.async {
            self.configureIfNeeded()
            if shouldRun {
                if !self.session.isRunning { self.session.startRunning() }
            } else {
                if self.session.isRunning { self.session.stopRunning() }
            }
        }
    }

    // MARK: - Configuration

    private func configureIfNeeded() {
        guard !isConfigured else { return }

        session.beginConfiguration()
        session.sessionPreset = .high

        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) {
            if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
            }
            configureForLowLight(device)
        }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        session.commitConfiguration()
        isConfigured = true
    }

    /// Bias the capture device toward gathering more light: enable hardware
    /// low-light boost where supported, keep continuous auto-exposure, and widen
    /// the frame-duration range (~8–15 fps) so auto-exposure can use a longer
    /// integration time in the dark.
    private func configureForLowLight(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()

            if device.isLowLightBoostSupported {
                device.automaticallyEnablesLowLightBoostWhenAvailable = true
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }

            let supportsRange = device.activeFormat.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= 8 && $0.maxFrameRate >= 15
            }
            if supportsRange {
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 15) // ≤ 15 fps
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 8)  // ≥ 8 fps → exposure up to 1/8 s
            }

            device.unlockForConfiguration()
        } catch {
            // Non-fatal — fall back to default capture behavior.
        }
    }
}

// MARK: - Frame processing

extension CameraSessionController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let now = CACurrentMediaTime()
        guard now - lastProcessTime >= minFrameInterval else { return }
        lastProcessTime = now

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let aspect = width > 0 ? CGFloat(height) / CGFloat(width) : 9.0 / 16.0

        let detectPeople = processPose
        let result = analyzer.analyze(
            pixelBuffer: pixelBuffer,
            orientation: .right,
            detectPeople: detectPeople,
            lowLightBoost: lowLightBoostEnabled
        )

        DispatchQueue.main.async {
            self.orientedAspect = aspect
            guard detectPeople else { return }
            self.latestAnalysis = FrameAnalysis(pose: result.pose, humanRects: result.humanRects)
        }
    }
}
