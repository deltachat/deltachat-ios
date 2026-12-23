import UIKit
@testable import DcCore

extension Bundle {
    @objc private class _This: NSObject {}
    internal static var module: Bundle {
        Bundle(for: _This.self)
    }
}

extension Array {
    func appending(_ newElement: Element) -> [Element] {
        var result = self
        result.append(newElement)
        return result
    }
}

extension DcContext {
    public func addPseudoTransport(addr: String) {
        dc_add_pseudo_transport(contextPointer, addr)
    }
}

extension UIImage? {
    func similarity(to image: UIImage?) -> Double {
        guard let cg1 = self?.cgImage,
              let cg2 = image?.cgImage,
              cg1.width == cg2.width,
              cg1.height == cg2.height,
              let data1 = cg1.dataProvider?.data,
              let data2 = cg2.dataProvider?.data else {
            return 0
        }

        let bytes1 = CFDataGetBytePtr(data1)!
        let bytes2 = CFDataGetBytePtr(data2)!

        let length = CFDataGetLength(data1)

        var totalError: Double = 0

        for i in 0..<length {
            let difference = Double(bytes1[i]) - Double(bytes2[i])
            totalError += difference * difference
        }

        let mse = totalError / Double(length)

        return max(0, 100 * (1 - mse / (255 * 255)))
    }
}
