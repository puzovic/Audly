import AppKit
import SceneKit

struct Bud {
    typealias Point = HeadphoneModel.Point
    let node = SCNNode()
    let side: Float

    static func pair(left: (at: Point, turned: Point), right: (at: Point, turned: Point), _ make: (Bud) -> Void) -> SCNNode {
        let root = SCNNode()
        root.eulerAngles.y = -HeadphoneScene.restAngle
        for (side, pose) in [(Float(-1), left), (1, right)] {
            let bud = Bud(side: side)
            make(bud)
            bud.node.simdPosition = pose.at
            bud.node.simdEulerAngles = pose.turned
            root.addChildNode(bud.node)
        }
        let group = SCNNode()
        group.addChildNode(root)
        return group
    }

    func add(_ solid: Solid, reach: Float = 1.6, cells: Int = 80, _ material: SCNMaterial) {
        node.addChildNode(solid.node(side: side, reach: reach, cells: cells, material))
    }

    func add(_ rings: [HeadphoneModel.Ring], _ material: SCNMaterial) {
        let placed = rings.map { $0.map { Point(side * $0.x, $0.y, $0.z) } }
        node.addChildNode(HeadphoneModel.mesh(side > 0 ? placed : placed.map { $0.reversed() }, material))
    }

    func lathe(_ profile: [(along: Float, radius: Float)], from base: Point, toward direction: Point, _ material: SCNMaterial) {
        let axis = simd_normalize(direction)
        let across = simd_normalize(simd_cross(axis, abs(axis.y) < 0.9 ? Point(0, 1, 0) : Point(0, 0, 1))), up = simd_cross(axis, across)
        add(profile.map { step in
            (0..<72).map { i in
                let angle = Float(i) / 72 * 2 * .pi
                return base + axis * step.along + (across * cos(angle) - up * sin(angle)) * step.radius
            }
        }, material)
    }

    func line(_ path: [Point], radius: Float, closed: Bool = true, _ material: SCNMaterial) {
        node.addChildNode(HeadphoneModel.line(path.map { Point(side * $0.x, $0.y, $0.z) }, around: Point(side * -0.1, 0, 0), radius: radius, closed: closed, material))
    }

    func ring(on solid: Solid, centre: Point, radius: Float, width: Float = 0.013, _ material: SCNMaterial) {
        line((0..<96).map { i in
            let angle = Float(i) / 96 * 2 * .pi
            return solid.surface(from: centre + Point(1.5, radius * cos(angle), radius * sin(angle)), toward: Point(-1, 0, 0))
        }, radius: width, material)
    }

    func belt(on solid: Solid, x: Float, bend: (Float) -> Float = { _ in 0 }, centre: SIMD2<Float> = .zero, width: Float = 0.009, _ material: SCNMaterial) {
        line((0..<120).map { i in
            let angle = Float(i) / 120 * 2 * .pi
            let out = Point(0, cos(angle), sin(angle))
            return solid.surface(from: Point(x + bend(angle), centre.x, centre.y) + out * 2, toward: -out)
        }, radius: width, material)
    }

    func patch(on solid: Solid, toward direction: Point, from inside: Point = .zero, size: SIMD2<Float>, turned: Float = 0, exponent: Float = 2, lift: Float = 0.006, rim: SCNMaterial? = nil, _ material: SCNMaterial) {
        let axis = simd_normalize(direction)
        let middle = solid.surface(from: inside + axis * 2.5, toward: -axis)
        let out = simd_normalize(solid.slope(middle))
        let flat = simd_normalize(simd_cross(Point(0, 1, 0), out)), high = simd_cross(out, flat)
        let wide = flat * cos(turned) + high * sin(turned), tall = high * cos(turned) - flat * sin(turned)
        func ring(_ scale: Float, _ lift: Float) -> HeadphoneModel.Ring {
            HeadphoneModel.superellipse(count: 56, exponent: exponent) { a, b in
                let start = middle + (wide * (a * size.x) + tall * (b * size.y)) * scale
                return solid.surface(from: start + out * 0.25, toward: -out) + out * lift
            }
        }
        if let rim { add([ring(1.16, -0.01), ring(1.15, lift * 0.8), ring(1, lift * 0.9)], rim) }
        add([ring(1.02, -0.01), ring(1, lift), ring(0.75, lift), ring(0.4, lift), ring(0.002, lift)], material)
    }

    func tip(at base: Point, toward direction: Point, radius: Float, length: Float, stem: SCNMaterial, _ material: SCNMaterial) {
        lathe([(-0.25, radius * 0.75), (0, radius * 0.66), (length * 0.4, radius * 0.5)], from: base, toward: direction, stem)
        let dome = HeadphoneModel.steps(24).map { t -> (along: Float, radius: Float) in
            let angle = t * .pi / 2
            return (length * (0.12 + 0.88 * sin(angle)), radius * (0.56 + 0.44 * pow(cos(angle), 0.7)))
        }
        lathe([(length * 0.3, radius * 0.5), (length * 0.06, radius * 0.86), (length * 0.02, radius * 0.95), (length * 0.05, radius * 0.99)] + dome
            + [(length * 0.985, radius * 0.47), (length * 0.9, radius * 0.42)], from: base, toward: direction, material)
        lathe([(length * 0.93, radius * 0.45), (length * 0.93, 0.0001)], from: base, toward: direction, HeadphoneModel.hollow())
    }
}
