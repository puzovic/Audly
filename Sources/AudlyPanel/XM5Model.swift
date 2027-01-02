import HeadphoneControl
import SceneKit

enum XM5Model {
    static func node(look: Finish.Look) -> SCNNode {
        let root = SCNNode()
        let body = HeadphoneModel.material(look.body, roughness: 0.55)
        let arch = Arch(width: 1.53, height: 1.6)
        let band = SCNNode()
        band.addChildNode(arch.band(from: -1.6, to: 1.6, rounding: 0.09, exponent: 3, { t in
            let end = abs(2 * t - 1)
            return (0.28 + 0.06 * HeadphoneModel.ease((end - 0.5) / 0.5), 0.19)
        }, body))
        band.enumerateHierarchy { node, _ in node.castsShadow = false }
        root.addChildNode(band)
        for side in [Float(1), -1] {
            root.addChildNode(arm(look, side: side))
            let cup = self.cup(look, side: side)
            cup.simdPosition = SIMD3(side * 1.3, -1.32, 0)
            cup.simdEulerAngles = SIMD3(0, 0, side * -0.5)
            root.addChildNode(cup)
        }
        return root
    }

    private static func arm(_ look: Finish.Look, side: Float) -> SCNNode {
        let node = SCNNode()
        let body = HeadphoneModel.material(look.body, roughness: 0.45)
        node.addChildNode(HeadphoneModel.strap([(1.36, 0.1, 0.085, 0.115), (1.37, -0.1, 0.085, 0.115), (1.4, -0.28, 0.085, 0.115)], side: side, exponent: 4, rounding: 0.01, body))
        node.addChildNode(HeadphoneModel.strap([(1.392, -0.2, 0.095, 0.125), (1.44, -0.4, 0.09, 0.125), (1.5, -0.58, 0.075, 0.125), (1.555, -0.76, 0.06, 0.125)],
                                               side: side, exponent: 4, rounding: 0.03, body))
        let ring = HeadphoneModel.strap([(1.386, -0.185, 0.09, 0.12), (1.392, -0.2, 0.09, 0.12), (1.395, -0.21, 0.09, 0.12)], side: side, exponent: 4, rounding: 0.004, HeadphoneModel.groove(look))
        node.addChildNode(ring)
        return node
    }

    private static func cup(_ look: Finish.Look, side: Float) -> SCNNode {
        let node = SCNNode()
        let cup = Cup(side: side, face: .init(height: 0.6, width: 0.535, exponent: 2.2, tilt: 0.25, drop: -0.04),
                      rim: .init(height: 0.99, width: 0.83, exponent: 2.25, tilt: 0.2))
        let body = HeadphoneModel.material(look.body, roughness: 0.5)
        node.addChildNode(cup.disc(depth: 0, scale: 1, HeadphoneModel.plate(look.disc, roughness: 0.42)))
        node.addChildNode(cup.shell(from: (0.006, 0, 1), to: (0.44, 1, 1), roundness: 1.28, body))
        node.addChildNode(cup.mesh([(0.44, 1, 1), (0.455, 1, 0.998), (0.46, 1, 0.985)], body))
        node.addChildNode(cup.mesh([(0.45, 1, 0.985), (0.48, 1, 0.985)], HeadphoneModel.groove(look)))
        node.addChildNode(cup.mesh([(0.468, 1, 0.975), (0.472, 1, 0.99), (0.482, 1, 0.996), (0.57, 1, 0.99), (0.6, 1, 0.98), (0.615, 1, 0.96), (0.62, 1, 0.9)], body))
        cup.cushion(from: 0.6, to: 0.95, outer: 0.975, inner: 0.58, HeadphoneModel.material(look.cushion, roughness: 0.75)).forEach(node.addChildNode)
        return node
    }
}
