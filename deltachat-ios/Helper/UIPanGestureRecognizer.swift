import UIKit

extension UIPanGestureRecognizer {
    func projectedEndPoint(in: UIView, inSeconds: Double) -> CGPoint {
        let location = location(in: view)
        let velocity = velocity(in: view)
        return CGPoint(
            x: location.x + velocity.x * inSeconds,
            y: location.y + velocity.y * inSeconds
        )
    }
}
