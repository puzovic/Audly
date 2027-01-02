import AppKit
import HeadphoneControl
import SceneKit

enum OnEarModel {
    private typealias Point = HeadphoneModel.Point
    private typealias Ring = HeadphoneModel.Ring

    private static let arch = Arch(width: 3.23, height: 3.57)
    private static let joint: Float = 0.861, bandEnd: Float = 1.93
    private static let cupRadius: Float = 1.45, faceRadius: Float = 1.135
    private static let segments = 120

    static func node(look: Finish.Look) -> SCNNode {
        let root = SCNNode()
        let band = headband(look)
        band.enumerateHierarchy { node, _ in node.castsShadow = false }
        root.addChildNode(band)
        for side in [Float(1), -1] {
            let cup = self.cup(look, side: side)
            cup.simdPosition = Point(side * 2.23, -2.64, 0)
            cup.simdEulerAngles = Point(0, 0, side * -0.587)
            root.addChildNode(cup)
        }
        return root
    }

    private static func headband(_ look: Finish.Look) -> SCNNode {
        let node = SCNNode()
        let body = HeadphoneModel.material(look.body, roughness: 0.55)

        let shell = HeadphoneModel.steps(80).map { arch.ring(at: (2 * $0 - 1) * joint, from: 0, thickness: 0.23, halfDepth: 0.49) }
        node.addChildNode(HeadphoneModel.mesh(shell, body))

        let padding = HeadphoneModel.steps(80).map { t -> Ring in
            let u = 2 * t - 1
            let edge = max(1 - pow(abs(u), 24), 0).squareRoot()
            let thickness = 0.02 + (0.1 + 0.3 * (1 - pow(abs(u), 1.8))) * edge
            return arch.ring(at: u * (joint - 0.012), from: 0.12, thickness: thickness, halfDepth: 0.4 + 0.05 * edge, exponent: 3)
        }
        node.addChildNode(HeadphoneModel.mesh(padding, HeadphoneModel.material(look.cushion, roughness: 0.75)))

        for side in [Float(1), -1] {
            let seam = [joint - 0.01, joint + 0.02].map { arch.ring(at: side * $0, from: 0.02, thickness: 0.21, halfDepth: 0.475) }
            node.addChildNode(HeadphoneModel.mesh(side > 0 ? seam : seam.reversed(), HeadphoneModel.groove(look)))

            let corner: Float = 0.3, start = joint + 0.009
            let length = (bandEnd - start) * arch.height
            var slider = HeadphoneModel.steps(90).map { t -> Ring in
                let angle = start + (bandEnd - start) * t
                let left = min((1 - t) * length, corner)
                let halfDepth = 0.5 - corner + (corner * corner - (corner - left) * (corner - left)).squareRoot()
                return arch.ring(at: side * angle, from: 0, thickness: 0.27 + 0.15 * HeadphoneModel.ease(t), halfDepth: halfDepth, lift: 0.3 * HeadphoneModel.ease((t - 0.6) / 0.4))
            }
            slider.insert(arch.ring(at: side * start, from: 0.1, thickness: 0.05, halfDepth: 0.4), at: 0)
            slider.append(arch.ring(at: side * bandEnd, from: 0.2, thickness: 0.02, halfDepth: 0.1, lift: 0.3))
            node.addChildNode(HeadphoneModel.mesh(side > 0 ? slider : slider.reversed(), body))
        }
        return node
    }

    private static func cup(_ look: Finish.Look, side: Float) -> SCNNode {
        let node = SCNNode()
        let body = HeadphoneModel.material(look.body, roughness: 0.52)
        let dark = HeadphoneModel.groove(look)

        func ring(_ depth: Float, _ radius: Float) -> Ring {
            (0..<segments).map { surface(depth, radius, angle: Float($0) / Float(segments) * 2 * .pi, side: side) }
        }
        func add(_ profile: [(Float, Float)], _ material: SCNMaterial) {
            let rings = profile.map { ring($0.0, $0.1) }
            node.addChildNode(HeadphoneModel.mesh(side > 0 ? rings : rings.map { $0.reversed() }, material))
        }

        let face = HeadphoneModel.plate(look.disc, roughness: 0.42)
        add([(0, 0.0001), (0, 0.6), (0, 1.05), (0, 1.11)], face)
        add([(0, 1.11), (-0.004, 1.125), (-0.016, 1.145), (-0.03, 1.162), (-0.12, 1.255), (-0.23, 1.37), (-0.26, 1.398), (-0.3, 1.422), (-0.35, 1.435),
             (-0.5, 1.446), (-0.64, 1.45), (-0.67, 1.44), (-0.68, 1.42)], body)
        add([(-0.67, 1.37), (-0.86, 1.37)], dark)
        add([(-0.7, 1.35), (-0.7, 1.41), (-0.708, 1.42), (-0.772, 1.42), (-0.78, 1.41), (-0.78, 1.35)], body)

        let cushion = (0...40).map { i -> (Float, Float) in
            let angle = (-0.36 + Float(i) / 40 * 1.5) * .pi
            let c = cos(angle), s = sin(angle)
            return (-1.1 - 0.31 * copysign(pow(abs(s), 0.62), s), 0.99 + 0.44 * copysign(pow(abs(c), 0.62), c))
        }
        add(cushion, HeadphoneModel.material(look.cushion, roughness: 0.75))
        add([(-0.98, 0.7), (-0.98, 0.0001)], HeadphoneModel.hollow())

        node.addChildNode(seam(dark, side: side))
        node.addChildNode(neck(body, side: side))
        return node
    }

    private static func surface(_ depth: Float, _ radius: Float, angle: Float, side: Float) -> Point {
        let shoulder: Float = 0.57, top: Float = 0.183
        let away = abs(atan2(sin(angle), cos(angle)))
        let reach = away > shoulder ? 1 : away > top ? 1 / cos(shoulder - away) : cos(top) / cos(shoulder - top) / cos(away)
        let share = depth < -0.8 ? 0 : HeadphoneModel.ease((radius - faceRadius) / (cupRadius - faceRadius))
        let distance = radius * (1 + (reach - 1) * share)
        return Point(side * depth, distance * cos(angle), distance * sin(angle))
    }

    private static func seam(_ material: SCNMaterial, side: Float) -> SCNNode {
        let bend: Float = 1.66, end: Float = 1.8
        let edge: [(depth: Float, radius: Float, angle: Float)] = [
            (-0.01, 1.135, bend), (-0.012, 1.14, bend + 0.04), (-0.03, 1.15, bend + 0.08), (-0.068, 1.19, end - 0.03), (-0.128, 1.25, end),
            (-0.237, 1.363, end), (-0.305, 1.413, end), (-0.45, 1.433, end), (-0.6, 1.44, end), (-0.68, 1.43, end),
        ]
        var path = edge.reversed().map { surface($0.depth, $0.radius, angle: -$0.angle, side: side) }
        path += (1..<90).map { surface(-0.01, 1.135, angle: (Float($0) / 45 - 1) * bend, side: side) }
        path += edge.map { surface($0.depth, $0.radius, angle: $0.angle, side: side) }
        return HeadphoneModel.line(path, around: Point(side * -0.9, 0, 0), radius: 0.016, material)
    }

    private static func neck(_ material: SCNMaterial, side: Float) -> SCNNode {
        HeadphoneModel.mesh(HeadphoneModel.steps(6).map { t in
            HeadphoneModel.superellipse(count: 40, exponent: 4) { a, b in
                Point(side * -0.36 + a * 0.13, 1.3 + 0.42 * t, b * (0.3 - 0.04 * t))
            }.reversed()
        }, material)
    }
}
