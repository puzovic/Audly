import AppKit
import HeadphoneControl
import SceneKit

extension Finish {
    struct Look {
        var body, disc, cushion, metal: NSColor
        var lightStage, darkStage: NSColor
    }
}

enum HeadphoneModel {
    typealias Point = SIMD3<Float>
    typealias Ring = [Point]
    private static let segments = 96

    static func node(look: Finish.Look) -> SCNNode {
        let root = SCNNode()
        let band = headband(look)
        band.enumerateHierarchy { node, _ in node.castsShadow = false }
        root.addChildNode(band)
        for side in [Float(1), -1] { root.addChildNode(arm(look, side: side)) }
        return root
    }

    private static let bandHalfWidth: Float = 1.5
    private static let bandHeight: Float = 1.34

    private static func headband(_ look: Finish.Look) -> SCNNode {
        let steps = 90
        var rings: [Ring] = []
        for i in 0...steps {
            let u = Float(i) / Float(steps) * 2 - 1
            let centre = bandPoint(u)
            let ahead = bandPoint(min(u + 0.01, 1.001)), behind = bandPoint(max(u - 0.01, -1.001))
            let along = simd_normalize(ahead - behind)
            let out = Point(along.y, -along.x, 0) * -1
            let crown = ease(1 - abs(u))
            let half = 0.215 + 0.15 * crown
            let thick = 0.165 + 0.02 * crown
            rings.append(superellipse(count: 48, exponent: 2.7) { a, b in
                centre + out * (a * thick) + Point(0, 0, b * half + 0.07 * crown)
            })
        }
        let node = SCNNode()
        node.addChildNode(mesh(rings.map { $0.reversed() }, material(look.body, roughness: 0.6)))
        return node
    }

    private static func bandPoint(_ u: Float) -> Point {
        let angle = u * .pi / 2
        let s = sin(angle), c = cos(angle)
        return Point(bandHalfWidth * copysign(pow(abs(s), 0.93), s), bandHeight * pow(max(c, 0), 0.9), 0)
    }

    private static func arm(_ look: Finish.Look, side: Float) -> SCNNode {
        let pivot = SCNNode()
        pivot.simdPosition = Point(side * bandHalfWidth, 0, 0)
        pivot.simdEulerAngles = Point(0, 0, side * -0.13)
        let body = material(look.body, roughness: 0.5)
        let metal = material(look.metal, roughness: 0.22, metalness: 1)

        pivot.addChildNode(post(from: 0.05, to: -0.1, x: 0.18, z: 0.232, round: 0.022, body))
        pivot.addChildNode(post(from: -0.06, to: -0.36, x: 0.115, z: 0.135, round: 0.01, body))
        let ring = post(from: 0.034, to: -0.034, x: 0.136, z: 0.15, round: 0.012, metal)
        ring.simdEulerAngles = Point(0, 0, side * 0.42)
        ring.simdPosition = Point(0, -0.36, 0)
        pivot.addChildNode(ring)
        pivot.addChildNode(post(from: -0.36, to: -0.93, x: 0.12, z: 0.14, round: 0.06, body))

        let cup = self.cup(look, side: side)
        cup.simdPosition = Point(side * 0.17, -1.6, 0)
        pivot.addChildNode(cup)
        return pivot
    }

    private static func post(from top: Float, to bottom: Float, x: Float, z: Float, round: Float, _ material: SCNMaterial) -> SCNNode {
        func ring(_ y: Float, inset: Float) -> Ring {
            superellipse(count: 40, exponent: 3.2) { a, b in Point(a * max(x - inset, 0.0001), y, b * max(z - inset, 0.0001)) }
        }
        let curve = (0...8).map { Float($0) / 8 * .pi / 2 }
        let head = [ring(top, inset: x)] + curve.map { ring(top - round * (1 - cos($0)), inset: round * (1 - sin($0))) }
        let tail = curve.map { ring(bottom + round * (1 - sin($0)), inset: round * (1 - cos($0))) } + [ring(bottom, inset: x)]
        return mesh((head + tail).map { $0.reversed() }, material)
    }

    private static func cup(_ look: Finish.Look, side: Float) -> SCNNode {
        let node = SCNNode()
        let discRadius: Float = 0.56, discDrop: Float = -0.08, depth: Float = 0.6

        func outline(_ x: Float, spread: Float, scale: Float = 1) -> Ring {
            (0..<segments).map { i in
                let angle = Float(i) / Float(segments) * 2 * .pi
                let circle = SIMD2<Float>(cos(angle), sin(angle)) * discRadius + SIMD2(discDrop, 0)
                let power: Float = 2 / 2.25
                var oval = SIMD2<Float>(copysign(pow(abs(cos(angle)), power), cos(angle)), 0.84 * copysign(pow(abs(sin(angle)), power), sin(angle)))
                let tilt: Float = 0.2
                oval = SIMD2(oval.x * cos(tilt) - oval.y * sin(tilt), oval.x * sin(tilt) + oval.y * cos(tilt))
                let point = (circle + (oval - circle) * spread) * scale
                return Point(side * x, point.x, point.y)
            }
        }
        let groove = self.groove(look)
        func add(_ rings: [Ring], _ material: SCNMaterial) {
            node.addChildNode(mesh(side > 0 ? rings : rings.map { $0.reversed() }, material))
        }

        add([outline(-0.008, spread: 0, scale: 0.0001), outline(-0.008, spread: 0, scale: 0.7), outline(-0.008, spread: 0, scale: 0.95),
             outline(-0.008, spread: 0, scale: 0.985)], material(look.disc, roughness: 0.4))
        add([outline(-0.03, spread: 0, scale: 0.95), outline(-0.03, spread: 0, scale: 1.02)], groove)
        var shell = [outline(-0.045, spread: 0, scale: 1.006), outline(-0.012, spread: 0, scale: 1.008), outline(-0.004, spread: 0, scale: 1.016),
                     outline(-0.004, spread: 0, scale: 1.03)]
        for i in 4...40 {
            let s = sin(Float(i) / 40 * .pi / 2)
            shell.append(outline(-0.004 - depth * (0.5 * s + 0.5 * (1 - (max(0, 1 - s * s)).squareRoot())), spread: s))
        }
        shell += [outline(-depth - 0.03, spread: 1), outline(-depth - 0.045, spread: 1, scale: 0.994), outline(-depth - 0.05, spread: 1, scale: 0.98)]
        add([outline(-depth - 0.03, spread: 1, scale: 0.985), outline(-depth - 0.12, spread: 1, scale: 0.975)], groove)
        add(shell, material(look.body, roughness: 0.52))
        var cushion: [Ring] = []
        for i in 0...32 {
            let t = Float(i) / 32
            let angle = -0.3 * Float.pi + t * 1.4 * .pi
            cushion.append(outline(-depth - 0.185 - 0.17 * sin(angle), spread: 1, scale: 0.8 + 0.198 * cos(angle)))
        }
        add(cushion, material(look.cushion, roughness: 0.75))
        add([outline(-depth - 0.12, spread: 1, scale: 0.66), outline(-depth - 0.12, spread: 1, scale: 0.0001)],
            hollow())
        return node
    }

    static func superellipse(count: Int, exponent: Float, _ point: (Float, Float) -> Point) -> Ring {
        (0..<count).map { i in
            let angle = Float(i) / Float(count) * 2 * .pi
            let c = cos(angle), s = sin(angle)
            return point(copysign(pow(abs(c), 2 / exponent), c), copysign(pow(abs(s), 2 / exponent), s))
        }
    }

    static func mesh(_ rings: [Ring], _ material: SCNMaterial) -> SCNNode {
        surface(rings, joinsEnds: true, material)
    }

    static func sheet(_ rows: [Ring], _ material: SCNMaterial) -> SCNNode {
        surface(rows, joinsEnds: false, material)
    }

    private static func surface(_ rings: [Ring], joinsEnds: Bool, _ material: SCNMaterial) -> SCNNode {
        let around = rings[0].count
        let points = rings.flatMap { $0 }
        var indices: [UInt32] = []
        for r in 0..<(rings.count - 1) {
            for i in 0..<(joinsEnds ? around : around - 1) {
                let a = UInt32(r * around + i), b = UInt32(r * around + (i + 1) % around)
                let c = a + UInt32(around), d = b + UInt32(around)
                indices += [a, c, b, b, c, d]
            }
        }
        return geometry(points, indices, material)
    }

    static func geometry(_ points: [Point], _ indices: [UInt32], normals: [Point]? = nil, _ material: SCNMaterial) -> SCNNode {
        let normals = normals ?? self.normals(points, indices)
        let geometry = SCNGeometry(
            sources: [SCNGeometrySource(vertices: points.map { SCNVector3($0) }), SCNGeometrySource(normals: normals.map { SCNVector3($0) })],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }

    private static func normals(_ points: [Point], _ indices: [UInt32]) -> [Point] {
        var normals = [Point](repeating: .zero, count: points.count)
        for t in stride(from: 0, to: indices.count, by: 3) {
            let (a, b, c) = (Int(indices[t]), Int(indices[t + 1]), Int(indices[t + 2]))
            let normal = simd_cross(points[b] - points[a], points[c] - points[a])
            normals[a] += normal; normals[b] += normal; normals[c] += normal
        }
        return normals.map { simd_length($0) > 0 ? simd_normalize($0) : Point(0, 1, 0) }
    }

    static func material(_ color: NSColor, roughness: CGFloat, metalness: CGFloat = 0) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = roughness
        material.metalness.contents = metalness
        material.isDoubleSided = true
        return material
    }
}
