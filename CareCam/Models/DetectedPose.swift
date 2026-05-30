import Foundation
import Vision

/// A single detected human body pose, expressed in the app's normalized
/// coordinate space: origin top-left, y increasing downward, range 0...1.
///
/// Vision reports points with a bottom-left origin; this type flips the y axis on
/// the way in so every other part of the app (bed zone, overlay drawing, in/out
/// evaluation) can share one consistent coordinate convention — see
/// `NormalizedRect`.
struct DetectedPose {
    /// Confident joints, keyed by Vision joint name, in top-left normalized space.
    let joints: [VNHumanBodyPoseObservation.JointName: CGPoint]
    /// A single representative point for the body, used for in/out-of-bed evaluation.
    let bodyPoint: CGPoint?

    init?(observation: VNHumanBodyPoseObservation, confidenceThreshold: Float = 0.3) {
        guard let recognized = try? observation.recognizedPoints(.all) else { return nil }

        var joints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        for (name, point) in recognized where point.confidence >= confidenceThreshold {
            joints[name] = CGPoint(x: CGFloat(point.location.x), y: 1 - CGFloat(point.location.y))
        }

        guard !joints.isEmpty else { return nil }
        self.joints = joints
        self.bodyPoint = Self.representativePoint(from: joints)
    }

    /// Prefers the hip root, then the hip midpoint, then the centroid of all joints.
    private static func representativePoint(
        from joints: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> CGPoint? {
        if let root = joints[.root] { return root }

        let hips = [joints[.leftHip], joints[.rightHip]].compactMap { $0 }
        if !hips.isEmpty { return centroid(of: hips) }

        return centroid(of: Array(joints.values))
    }

    private static func centroid(of points: [CGPoint]) -> CGPoint? {
        guard !points.isEmpty else { return nil }
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }

    /// Joint pairs used to draw bones in the debug skeleton overlay.
    static let skeletonConnections: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
        (.neck, .leftShoulder), (.neck, .rightShoulder),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.neck, .root),
        (.root, .leftHip), (.root, .rightHip),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
    ]
}
