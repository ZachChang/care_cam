import SwiftUI
import Vision

/// Maps normalized top-left coordinates (0...1) to view coordinates for a preview
/// displayed with `.resizeAspectFill` (center-crop). The inverse mapping converts
/// touch points back to normalized space for drag-to-draw zone editing.
struct AspectFillTransform {
    let viewSize: CGSize
    /// width / height of the upright image.
    let imageAspect: CGFloat

    private var scaledSize: CGSize {
        guard viewSize.width > 0, viewSize.height > 0, imageAspect > 0 else { return viewSize }
        let viewAspect = viewSize.width / viewSize.height
        if imageAspect > viewAspect {
            return CGSize(width: viewSize.height * imageAspect, height: viewSize.height)
        } else {
            return CGSize(width: viewSize.width, height: viewSize.width / imageAspect)
        }
    }

    private var origin: CGPoint {
        let s = scaledSize
        return CGPoint(x: (viewSize.width - s.width) / 2, y: (viewSize.height - s.height) / 2)
    }

    func point(_ n: CGPoint) -> CGPoint {
        let s = scaledSize
        let o = origin
        return CGPoint(x: o.x + n.x * s.width, y: o.y + n.y * s.height)
    }

    func rect(_ r: NormalizedRect) -> CGRect {
        let topLeft = point(CGPoint(x: r.x, y: r.y))
        let bottomRight = point(CGPoint(x: r.maxX, y: r.maxY))
        return CGRect(
            x: topLeft.x,
            y: topLeft.y,
            width: bottomRight.x - topLeft.x,
            height: bottomRight.y - topLeft.y
        )
    }

    func normalized(_ p: CGPoint) -> CGPoint {
        let s = scaledSize
        let o = origin
        let nx = s.width > 0 ? (p.x - o.x) / s.width : 0
        let ny = s.height > 0 ? (p.y - o.y) / s.height : 0
        return CGPoint(x: min(max(nx, 0), 1), y: min(max(ny, 0), 1))
    }
}

/// Draws the bed zone and (optionally) the detected body-pose skeleton on top of
/// the camera preview.
struct PoseOverlay: View {
    let pose: DetectedPose?
    let zone: NormalizedRect
    let showSkeleton: Bool
    let zoneColor: Color
    let imageAspect: CGFloat
    var humanRects: [CGRect] = []

    var body: some View {
        Canvas { context, size in
            let transform = AspectFillTransform(viewSize: size, imageAspect: imageAspect)

            let zoneRect = transform.rect(zone.clamped())
            let zonePath = Path(roundedRect: zoneRect, cornerRadius: 8)
            context.fill(zonePath, with: .color(zoneColor.opacity(0.12)))
            context.stroke(zonePath, with: .color(zoneColor), lineWidth: 3)

            guard showSkeleton else { return }

            for rect in humanRects {
                let normalized = NormalizedRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
                let boxPath = Path(roundedRect: transform.rect(normalized), cornerRadius: 4)
                context.stroke(boxPath, with: .color(.purple), lineWidth: 2)
            }

            guard let pose else { return }

            for (a, b) in DetectedPose.skeletonConnections {
                guard let pa = pose.joints[a], let pb = pose.joints[b] else { continue }
                var bone = Path()
                bone.move(to: transform.point(pa))
                bone.addLine(to: transform.point(pb))
                context.stroke(bone, with: .color(.cyan), lineWidth: 2)
            }

            for joint in pose.joints.values {
                let p = transform.point(joint)
                let r: CGFloat = 4
                context.fill(
                    Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                    with: .color(.yellow)
                )
            }

            if let bodyPoint = pose.bodyPoint {
                let p = transform.point(bodyPoint)
                let r: CGFloat = 7
                context.stroke(
                    Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                    with: .color(.white),
                    lineWidth: 2
                )
            }
        }
    }
}
