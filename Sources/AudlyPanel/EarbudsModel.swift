import AppKit
import HeadphoneControl
import SceneKit

enum EarbudsModel {
    private typealias Point = HeadphoneModel.Point
    private typealias Ring = HeadphoneModel.Ring

    static func node(look: Finish.Look) -> SCNNode {
        let root = SCNNode()
        root.eulerAngles.y = -HeadphoneScene.restAngle
        let left = earbud(look, side: -1)
        left.simdPosition = Point(-1.0, -0.28, 0.45)
        left.simdEulerAngles = Point(-0.08, 1.02, -0.1)
        let right = earbud(look, side: 1)
        right.simdPosition = Point(0.6, 0.36, -0.45)
        right.simdEulerAngles = Point(-0.05, 2.2, 0.12)
        root.addChildNode(left)
        root.addChildNode(right)
        let group = SCNNode()
        group.addChildNode(root)
        return group
    }

    private static func earbud(_ look: Finish.Look, side: Float) -> SCNNode {
        let node = SCNNode()
        func add(_ rings: [Ring], _ material: SCNMaterial, to parent: SCNNode? = nil) {
            (parent ?? node).addChildNode(HeadphoneModel.mesh(side > 0 ? rings : rings.map { $0.reversed() }, material))
        }

        func surface(_ t: Float, _ a: Float, _ b: Float, scale: Float = 1) -> Point {
            let angle = t * .pi
            let x = 0.34 * copysign(pow(abs(cos(angle)), 0.8), cos(angle)) - 0.12
            let inner = max(0, (t - 0.5) * 2)
            let size = pow(max(sin(angle), 0.0001), 0.62) * (1 - 0.16 * inner) * scale
            let tilt: Float = 0.5
            let y = a * 0.86, z = b * 0.7
            return Point(side * x * (t < 0.5 ? 1 : 1.35), (y * cos(tilt) - z * sin(tilt)) * size + 0.05 * inner,
                         (y * sin(tilt) + z * cos(tilt)) * size + 0.08 * inner)
        }
        func body(_ t: Float, scale: Float = 1) -> Ring {
            HeadphoneModel.superellipse(count: 96, exponent: 2.35) { surface(t, $0, $1, scale: scale) }
        }
        func range(_ from: Float, _ to: Float, _ steps: Int = 28) -> [Float] { (0...steps).map { from + (to - from) * Float($0) / Float(steps) } }

        add(range(0, 0.44).map { body($0) }, HeadphoneModel.material(look.disc, roughness: 0.24))
        let seam = look.cushion.blended(withFraction: 0.55, of: .black) ?? look.cushion
        add([body(0.43, scale: 0.985), body(0.48, scale: 0.985)], HeadphoneModel.material(seam, roughness: 0.9))
        add(range(0.47, 1).map { body($0) }, HeadphoneModel.material(look.body, roughness: 0.6))

        func pill(_ size: Float, height: Float) -> Ring {
            (0..<64).map { i in
                let angle = Float(i) / 64 * 2 * .pi
                let along = (0.3 * copysign(pow(abs(cos(angle)), 0.55), cos(angle))) * size + 0.62
                let t = 0.225 + 0.05 * copysign(pow(abs(sin(angle)), 0.8), sin(angle)) * size
                let c = cos(along), s = sin(along)
                return surface(t, copysign(pow(abs(c), 2 / 2.35), c), copysign(pow(abs(s), 2 / 2.35), s)) + Point(side * height, 0, 0)
            }
        }
        add([pill(1.12, height: -0.01), pill(1.12, height: 0.006), pill(1, height: 0.008)], HeadphoneModel.material(seam, roughness: 0.8))
        add([pill(1, height: 0.004), pill(0.94, height: 0.018), pill(0.6, height: 0.022), pill(0.001, height: 0.022)],
            HeadphoneModel.material(look.metal, roughness: 0.34, metalness: 1))

        let tip = SCNNode()
        tip.simdPosition = Point(side * -0.5, 0.1, 0.16)
        tip.simdEulerAngles = Point(0, side * 0.42, side * -0.12)
        node.addChildNode(tip)
        func circle(_ x: Float, _ radius: Float) -> Ring {
            (0..<64).map { i in
                let angle = Float(i) / 64 * 2 * .pi
                return Point(side * -x, radius * 1.08 * cos(angle), radius * sin(angle))
            }
        }
        add([circle(-0.12, 0.3), circle(0.05, 0.27), circle(0.2, 0.2), circle(0.34, 0.18)], HeadphoneModel.material(look.body, roughness: 0.5), to: tip)
        let dome = range(0, 1, 24).map { t -> Ring in
            let angle = t * .pi / 2
            return circle(0.2 + 0.46 * sin(angle), 0.17 + 0.25 * pow(cos(angle), 0.75))
        }
        add([circle(0.26, 0.2), circle(0.2, 0.36), circle(0.185, 0.41)] + dome + [circle(0.6, 0.145)], HeadphoneModel.material(look.cushion, roughness: 0.8), to: tip)
        add([circle(0.6, 0.15), circle(0.6, 0.0001)], HeadphoneModel.material(NSColor(white: 0.05, alpha: 1), roughness: 0.95), to: tip)
        return node
    }
}
