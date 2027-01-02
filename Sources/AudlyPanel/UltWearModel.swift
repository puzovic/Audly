import HeadphoneControl
import SceneKit

enum UltWearModel {
    static func node(look: Finish.Look) -> SCNNode {
        let root = SCNNode()
        let body = HeadphoneModel.material(look.body, roughness: 0.5)
        let arch = Arch(width: 1.55, height: 1.66)
        let joint: Float = 0.75, end: Float = 1.59
        let band = SCNNode()
        band.addChildNode(arch.band(from: -joint, to: joint, rounding: 0.012, exponent: 2.9, { t in
            (0.27 + 0.115 * (1 - pow(abs(2 * t - 1), 2.4)), 0.24)
        }, HeadphoneModel.material(look.cushion.blended(withFraction: 0.5, of: look.body) ?? look.body, roughness: 0.7)))
        for side in [Float(1), -1] {
            let from = joint + 0.008
            band.addChildNode(arch.band(from: side > 0 ? from : -end, to: side > 0 ? end : -from, rounding: 0.012, exponent: 3, { t in
                (0.27 + 0.045 * HeadphoneModel.ease(side > 0 ? t : 1 - t), 0.24 - 0.012 * HeadphoneModel.ease(side > 0 ? t : 1 - t))
            }, body))
            band.addChildNode(arch.seam(at: side * joint, inset: 0.012, thickness: 0.25, halfDepth: 0.226, exponent: 3, HeadphoneModel.groove(look)))
            band.addChildNode(HeadphoneModel.strap([(1.39, 0.02, 0.145, 0.215), (1.39, -0.06, 0.145, 0.215)], side: side, rounding: 0.004, HeadphoneModel.groove(look)))
            band.addChildNode(HeadphoneModel.strap([(1.392, -0.045, 0.155, 0.225), (1.392, -0.1, 0.152, 0.212), (1.39, -0.17, 0.148, 0.206), (1.388, -0.24, 0.145, 0.216), (1.385, -0.31, 0.14, 0.25), (1.378, -0.38, 0.13, 0.31), (1.365, -0.45, 0.11, 0.39), (1.34, -0.53, 0.08, 0.48)],
                                                   side: side, exponent: 2.8, rounding: 0.012, body))
        }
        band.enumerateHierarchy { node, _ in node.castsShadow = false }
        root.addChildNode(band)
        for side in [Float(1), -1] {
            let cup = self.cup(look, side: side)
            cup.simdPosition = SIMD3(side * 1.3, -1.17, 0)
            cup.simdEulerAngles = SIMD3(0, 0, side * -0.52)
            root.addChildNode(cup)
        }
        return root
    }

    private static func cup(_ look: Finish.Look, side: Float) -> SCNNode {
        let node = SCNNode()
        let cup = Cup(side: side, face: .init(height: 0.555, width: 0.555, drop: -0.06), rim: .init(height: 1, width: 0.86, exponent: 2.25, tilt: 0.2))
        let body = HeadphoneModel.material(look.body, roughness: 0.5), dark = HeadphoneModel.groove(look)
        node.addChildNode(cup.disc(depth: 0, scale: 1, HeadphoneModel.plate(look.disc, roughness: 0.42)))
        node.addChildNode(cup.mesh([(0.006, 0, 1), (0.02, 0, 1.03), (0.13, 0, 1.31), (0.15, 0, 1.345), (0.16, 0, 1.35), (0.2, 0, 1.35)], HeadphoneModel.material(look.body, roughness: 0.4)))
        node.addChildNode(cup.mesh([(0.18, 0, 1.33), (0.18, 0, 1.4)], dark))
        node.addChildNode(cup.mesh([(0.2, 0, 1.372), (0.165, 0.0, 1.374), (0.158, 0.0, 1.385)], body))
        let edge: Cup.Step = (0.158, 0, 1.385)
        node.addChildNode(cup.shell(from: edge, to: (0.47, 1, 1), roundness: 1.4, body))
        node.addChildNode(cup.mesh([(0.47, 1, 1), (0.53, 1, 0.995), (0.55, 1, 0.985), (0.555, 1, 0.96)], body))
        cup.cushion(from: 0.555, to: 0.93, outer: 0.985, inner: 0.56, exponent: 2.8, HeadphoneModel.material(look.cushion, roughness: 0.75)).forEach(node.addChildNode)

        let bend: Float = 1.75
        var hook: [(angle: Float, step: Cup.Step)] = HeadphoneModel.steps(6).map { t in
            let s = sin(t * 0.8 * .pi / 2)
            return (bend + 0.05 * t, (0.158 + 0.312 * (1 - pow(1 - pow(s, 1.4), 1 / 1.4)), s, 1.385 - 0.385 * s))
        }
        let last = hook[6].step
        hook += HeadphoneModel.steps(14).map { t in (bend + 0.05 - 1.35 * t, (last.depth, last.spread, last.scale + 0.004)) }
        node.addChildNode(cup.line(hook, radius: 0.009, dark))
        node.addChildNode(cup.line(hook.map { (-$0.angle, $0.step) }, radius: 0.009, dark))

        let mesh = HeadphoneModel.material(look.metal.blended(withFraction: 0.35, of: .black) ?? look.metal, roughness: 0.45, metalness: 0.8)
        let crescent = HeadphoneModel.steps(24).map { t -> [HeadphoneModel.Point] in
            let u = 2 * t - 1
            let low = 1.345 - 0.24 * (1 - u * u).squareRoot()
            return HeadphoneModel.steps(8).map { k in
                let scale = low + (1.345 - low) * k
                let depth = 0.006 + 0.144 * (scale - 1) / 0.345
                return cup.point(u * 0.33, (depth - 0.006, 0, scale))
            }
        }
        node.addChildNode(HeadphoneModel.sheet(side > 0 ? crescent : crescent.map { $0.reversed() }, mesh))
        return node
    }
}
