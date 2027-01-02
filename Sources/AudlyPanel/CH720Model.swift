import HeadphoneControl
import SceneKit

enum CH720Model {
    static func node(look: Finish.Look) -> SCNNode {
        let root = SCNNode()
        let body = HeadphoneModel.material(look.body, roughness: 0.55)
        let arch = Arch(width: 1.74, height: 1.86)
        let joint: Float = 0.76, end: Float = 1.84
        let band = SCNNode()
        band.addChildNode(arch.band(from: -joint, to: joint, rounding: 0.01, exponent: 5, { _ in (0.14, 0.225) }, body))
        band.addChildNode(arch.band(from: -joint + 0.01, to: joint - 0.01, inset: 0.08, rounding: 0.03, exponent: 3, { t in
            (0.1 + 0.16 * (1 - pow(abs(2 * t - 1), 2)), 0.215)
        }, HeadphoneModel.material(look.cushion, roughness: 0.75)))
        for side in [Float(1), -1] {
            let from = joint + 0.006, to = end
            band.addChildNode(arch.band(from: side > 0 ? from : -to, to: side > 0 ? to : -from, rounding: 0.03, exponent: 4, { t in
                (0.18 + 0.07 * HeadphoneModel.ease((side > 0 ? t : 1 - t) * 1.6), 0.225)
            }, body))
            band.addChildNode(arch.seam(at: side * joint, inset: 0.012, thickness: 0.155, halfDepth: 0.213, exponent: 4, HeadphoneModel.groove(look)))
        }
        band.enumerateHierarchy { node, _ in node.castsShadow = false }
        root.addChildNode(band)
        for side in [Float(1), -1] {
            let cup = self.cup(look, side: side)
            cup.simdPosition = SIMD3(side * 1.27, -1.06, 0)
            cup.simdEulerAngles = SIMD3(0, 0, side * -0.53)
            root.addChildNode(cup)
        }
        return root
    }

    private static func cup(_ look: Finish.Look, side: Float) -> SCNNode {
        let node = SCNNode()
        let cup = Cup(side: side, face: .init(height: 0.655, width: 0.655, drop: -0.02), rim: .init(height: 1, width: 0.86, exponent: 2.25, tilt: 0.2))
        let body = HeadphoneModel.material(look.body, roughness: 0.55), dark = HeadphoneModel.groove(look)
        node.addChildNode(cup.disc(depth: -0.014, scale: 0.98, HeadphoneModel.plate(look.disc, roughness: 0.48)))
        node.addChildNode(cup.mesh([(0.012, 0, 0.95), (0.012, 0, 1.01)], dark))
        let shell = HeadphoneModel.steps(30).map { t -> Cup.Step in (0.004 + 0.4 * pow(t, 0.9), pow(t, 1.7), 1.012 - 0.012 * t) }
        node.addChildNode(cup.mesh([(0.03, 0, 0.99), (0.006, 0, 1), (0.004, 0, 1.004)] + shell + [(0.42, 1, 0.998), (0.428, 1, 0.985)], body))
        node.addChildNode(cup.mesh([(0.42, 1, 0.985), (0.45, 1, 0.985)], dark))
        cup.cushion(from: 0.42, to: 0.88, outer: 1.005, inner: 0.56, exponent: 2.8, HeadphoneModel.material(look.cushion, roughness: 0.75)).forEach(node.addChildNode)

        let bend: Float = 1.75
        var hook: [(angle: Float, step: Cup.Step)] = HeadphoneModel.steps(8).map { t in (bend + 0.12 * t, (0.004 + 0.4 * pow(t * 0.72, 0.9), pow(t * 0.72, 1.7), 1.016)) }
        hook += HeadphoneModel.steps(10).map { t in (bend + 0.12 - 1.1 * t, (0.004 + 0.4 * pow(0.72, 0.9), pow(0.72, 1.7), 1.006)) }
        node.addChildNode(cup.line(hook, radius: 0.009, dark))
        node.addChildNode(cup.line(hook.map { (-$0.angle, $0.step) }, radius: 0.009, dark))

        let pill = HeadphoneModel.material(look.cushion.blended(withFraction: 0.45, of: .black) ?? look.cushion, roughness: 0.6, metalness: 0.4)
        func spot(_ size: Float, _ height: Float) -> HeadphoneModel.Ring {
            HeadphoneModel.superellipse(count: 40, exponent: 2.6) { a, b in SIMD3(side * (0.014 + height), 0.44 + a * 0.1 * size, b * 0.055 * size) }
        }
        let rings = [spot(1, -0.002), spot(1, 0.006), spot(0.8, 0.008), spot(0.001, 0.008)]
        node.addChildNode(HeadphoneModel.mesh(side > 0 ? rings : rings.map { $0.reversed() }, pill))
        return node
    }
}
