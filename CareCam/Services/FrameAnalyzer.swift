import Foundation
import Vision
import CoreImage
import CoreVideo

/// Raw per-frame detector outputs in the app's top-left normalized space.
struct FrameAnalysisResult {
    var pose: DetectedPose?
    /// Human bounding boxes — coarser presence that survives partial occlusion.
    var humanRects: [CGRect]
}

/// Runs the on-device vision detectors (pose + human rectangles). In low light,
/// frames are adaptively brightened *before* Vision runs so the detector has a
/// better-lit image to work with (the displayed preview is untouched).
///
/// All processing is on-device; pixel buffers are never stored or transmitted.
final class FrameAnalyzer {
    private let poseRequest = VNDetectHumanBodyPoseRequest()
    private let humanRequest = VNDetectHumanRectanglesRequest()
    private let ciContext = CIContext(options: [.workingColorSpace: NSNull()])
    private let brightnessGridSize = 12

    init() {
        humanRequest.upperBodyOnly = false
    }

    func analyze(
        pixelBuffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        detectPeople: Bool,
        lowLightBoost: Bool
    ) -> FrameAnalysisResult {
        guard detectPeople else {
            return FrameAnalysisResult(pose: nil, humanRects: [])
        }

        let baseImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
        let detectionImage: CIImage
        if lowLightBoost {
            detectionImage = brightened(baseImage, brightness: sceneBrightness(baseImage))
        } else {
            detectionImage = baseImage
        }

        let handler = VNImageRequestHandler(ciImage: detectionImage, options: [:])
        try? handler.perform([poseRequest, humanRequest])

        var pose: DetectedPose?
        if let observation = poseRequest.results?.first {
            pose = DetectedPose(observation: observation)
        }
        let rects: [CGRect] = (humanRequest.results ?? []).map { observation in
            let box = observation.boundingBox // bottom-left normalized
            return CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        }
        return FrameAnalysisResult(pose: pose, humanRects: rects)
    }

    /// Adaptively raises exposure for dark frames (no-op once the scene is bright
    /// enough), with a mild shadow lift. EV is capped to avoid amplifying noise
    /// into garbage.
    private func brightened(_ image: CIImage, brightness: Float) -> CIImage {
        let target: Float = 110
        guard brightness > 1, brightness < target else { return image }
        let ev = min(log2(target / brightness), 2.5) // up to ~5.6x
        return image
            .applyingFilter("CIExposureAdjust", parameters: ["inputEV": ev])
            .applyingFilter("CIGammaAdjust", parameters: ["inputPower": 0.85])
    }

    /// Mean luminance (0...255) of a tiny downsampled grayscale full-frame —
    /// used to decide how much brightening to apply.
    private func sceneBrightness(_ image: CIImage) -> Float {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return 128 }

        let moved = image.transformed(by: CGAffineTransform(
            translationX: -extent.origin.x,
            y: -extent.origin.y
        ))
        let scaled = moved.transformed(by: CGAffineTransform(
            scaleX: CGFloat(brightnessGridSize) / extent.width,
            y: CGFloat(brightnessGridSize) / extent.height
        ))
        let gray = scaled.applyingFilter("CIPhotoEffectMono")

        let count = brightnessGridSize * brightnessGridSize
        var bytes = [UInt8](repeating: 0, count: count * 4)
        ciContext.render(
            gray,
            toBitmap: &bytes,
            rowBytes: brightnessGridSize * 4,
            bounds: CGRect(x: 0, y: 0, width: brightnessGridSize, height: brightnessGridSize),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        var sum: Float = 0
        for i in 0..<count { sum += Float(bytes[i * 4]) }
        return sum / Float(count)
    }
}
