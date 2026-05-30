import Foundation

/// A rectangle expressed in normalized image coordinates in the range 0...1,
/// where (0, 0) is the top-left corner and (1, 1) is the bottom-right corner.
///
/// Using normalized coordinates keeps the bed zone independent of the camera
/// resolution or the on-screen preview size, so the same zone is valid whether
/// it is drawn on a preview, evaluated against a Vision observation, or restored
/// from persisted settings.
struct NormalizedRect: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// A sensible starting bed zone covering the lower-center of the frame.
    static let `default` = NormalizedRect(x: 0.20, y: 0.45, width: 0.60, height: 0.45)

    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
    var maxX: Double { x + width }
    var maxY: Double { y + height }

    /// Returns true if a normalized point lies inside this rectangle (inclusive edges).
    func contains(x px: Double, y py: Double) -> Bool {
        px >= x && px <= maxX && py >= y && py <= maxY
    }

    /// Clamps origin and size so the rectangle stays fully within the 0...1 frame.
    func clamped() -> NormalizedRect {
        let w = min(max(width, 0), 1)
        let h = min(max(height, 0), 1)
        let cx = min(max(x, 0), 1 - w)
        let cy = min(max(y, 0), 1 - h)
        return NormalizedRect(x: cx, y: cy, width: w, height: h)
    }
}
