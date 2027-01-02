import AppKit
import HeadphoneControl
import SceneKit

extension HeadphoneModel {
    static func steps(_ count: Int) -> [Float] { (0...count).map { Float($0) / Float(count) } }

    static func ease(_ t: Float) -> Float { let c = min(max(t, 0), 1); return c * c * (3 - 2 * c) }

    static func groove(_ look: Finish.Look) -> SCNMaterial {
        material(look.cushion.blended(withFraction: 0.55, of: .black) ?? look.cushion, roughness: 0.9)
    }

    static func plate(_ color: NSColor, roughness: CGFloat) -> SCNMaterial {
        let plate = material(color, roughness: roughness)
        plate.emission.contents = color.blended(withFraction: 0.84, of: .black)
        return plate
    }

    static func hollow() -> SCNMaterial { material(NSColor(white: 0.05, alpha: 1), roughness: 0.95) }

    static func line(_ path: [Point], around inside: Point, radius: Float, closed: Bool = false, _ material: SCNMaterial) -> SCNNode {
        let last = path.count - 1
        let rings = path.indices.map { i -> Ring in
            let ahead = closed ? path[(i + 1) % path.count] : path[min(i + 1, last)]
            let behind = closed ? path[(i + last) % path.count] : path[max(i - 1, 0)]
            let along = simd_normalize(ahead - behind)
            let across = simd_normalize(simd_cross(along, path[i] - inside))
            let out = simd_cross(across, along)
            return (0..<10).map { k in
                let angle = Float(k) / 10 * 2 * .pi
                return path[i] + (across * cos(angle) + out * sin(angle)) * radius
            }
        }
        return mesh(closed ? rings + [rings[0]] : rings, material)
    }

    static func strap(_ path: [(x: Float, y: Float, half: Float, depth: Float)], side: Float, exponent: Float = 3, rounding: Float = 0.05, _ material: SCNMaterial) -> SCNNode {
        func ring(_ i: Int, slide: Float, shrink: Float) -> Ring {
            let here = path[i], ahead = path[min(i + 1, path.count - 1)], behind = path[max(i - 1, 0)]
            let along = simd_normalize(Point(ahead.x - behind.x, ahead.y - behind.y, 0))
            let across = Point(along.y, -along.x, 0)
            let centre = Point(here.x, here.y, 0) + along * slide
            return superellipse(count: 40, exponent: exponent) { a, b in
                let point = centre + across * (a * max(here.half - shrink, 0.0005)) + Point(0, 0, b * max(here.depth - shrink, 0.0005))
                return Point(side * point.x, point.y, point.z)
            }
        }
        let curve = steps(6).map { $0 * .pi / 2 }
        let last = path.count - 1
        var rings = [ring(0, slide: 0, shrink: 1)] + curve.map { ring(0, slide: rounding * (1 - cos($0)), shrink: rounding * (1 - sin($0))) }
        rings += (1..<last).map { ring($0, slide: 0, shrink: 0) }
        rings += curve.map { ring(last, slide: -rounding * (1 - sin($0)), shrink: rounding * (1 - cos($0))) } + [ring(last, slide: 0, shrink: 1)]
        return mesh(side > 0 ? rings : rings.map { $0.reversed() }, material)
    }
}

struct Arch {
    var width: Float, height: Float

    func ring(at angle: Float, from inset: Float, thickness: Float, halfDepth: Float, exponent: Float = 5, lift: Float = 0) -> HeadphoneModel.Ring {
        let outer = SIMD3(width * sin(angle), height * cos(angle), 0)
        let across = -simd_normalize(SIMD3(height * sin(angle), width * cos(angle), 0))
        let inward = simd_normalize(across + SIMD3(0, lift, 0))
        return HeadphoneModel.superellipse(count: 56, exponent: exponent) { a, b in
            outer + inward * (inset + thickness / 2 * (1 + a)) + SIMD3(0, 0, b * halfDepth)
        }
    }

    func band(from start: Float, to end: Float, inset: Float = 0, rounding: Float, exponent: Float,
              _ size: (Float) -> (thickness: Float, halfDepth: Float), _ material: SCNMaterial) -> SCNNode {
        let length = max((end - start) * (width + height) / 2, 0.001)
        func ring(_ t: Float) -> HeadphoneModel.Ring {
            let (thickness, halfDepth) = size(t)
            let left = min(min(t, 1 - t) * length, rounding)
            let shrink = rounding - (rounding * rounding - (rounding - left) * (rounding - left)).squareRoot()
            return self.ring(at: start + (end - start) * t, from: inset + shrink, thickness: max(thickness - 2 * shrink, 0.001),
                             halfDepth: max(halfDepth - shrink, 0.001), exponent: exponent)
        }
        let corner = rounding / length
        let near = HeadphoneModel.steps(8).map { corner * (1 - cos($0 * .pi / 2)) }
        let marks = near + HeadphoneModel.steps(70).dropFirst().dropLast().map { corner + (1 - 2 * corner) * $0 } + near.reversed().map { 1 - $0 }
        var rings = marks.map(ring)
        rings.insert(self.ring(at: start, from: inset + size(0).thickness / 2, thickness: 0.0005, halfDepth: 0.0005), at: 0)
        rings.append(self.ring(at: end, from: inset + size(1).thickness / 2, thickness: 0.0005, halfDepth: 0.0005))
        return HeadphoneModel.mesh(rings, material)
    }

    func seam(at angle: Float, inset: Float, thickness: Float, halfDepth: Float, width: Float = 0.022, exponent: Float, _ material: SCNMaterial) -> SCNNode {
        HeadphoneModel.mesh([angle - width / 2, angle + width / 2].map {
            ring(at: $0, from: inset, thickness: thickness, halfDepth: halfDepth, exponent: exponent)
        }, material)
    }
}

struct Cup {
    struct Oval {
        var height: Float, width: Float
        var exponent: Float = 2, tilt: Float = 0, drop: Float = 0

        func point(_ angle: Float) -> SIMD2<Float> {
            let c = cos(angle), s = sin(angle), power = 2 / exponent
            let y = height * copysign(pow(abs(c), power), c), z = width * copysign(pow(abs(s), power), s)
            return SIMD2(y * cos(tilt) - z * sin(tilt) + drop, y * sin(tilt) + z * cos(tilt))
        }
    }

    typealias Step = (depth: Float, spread: Float, scale: Float)

    var side: Float
    var face: Oval, rim: Oval

    func point(_ angle: Float, _ step: Step) -> HeadphoneModel.Point {
        let from = face.point(angle), to = rim.point(angle)
        let spot = (from + (to - from) * step.spread) * step.scale
        return SIMD3(side * -step.depth, spot.x, spot.y)
    }

    func mesh(_ profile: [Step], _ material: SCNMaterial) -> SCNNode {
        let count = 128
        let rings = profile.map { step in (0..<count).map { point(Float($0) / Float(count) * 2 * .pi, step) } }
        return HeadphoneModel.mesh(side > 0 ? rings : rings.map { $0.reversed() }, material)
    }

    func disc(depth: Float, scale: Float, _ material: SCNMaterial) -> SCNNode {
        mesh([(depth, 0, 0.0001), (depth, 0, scale * 0.7), (depth, 0, scale * 0.96), (depth, 0, scale * 0.985), (depth + 0.006, 0, scale)], material)
    }

    func shell(from start: Step, to end: Step, roundness: Float, _ material: SCNMaterial) -> SCNNode {
        mesh(HeadphoneModel.steps(36).map { t in
            let s = sin(t * .pi / 2)
            let sink = 1 - pow(max(1 - pow(s, roundness), 0), 1 / roundness)
            return (start.depth + (end.depth - start.depth) * sink, start.spread + (end.spread - start.spread) * s, start.scale + (end.scale - start.scale) * s)
        }, material)
    }

    func cushion(from near: Float, to far: Float, outer: Float, inner: Float, exponent: Float = 3, _ material: SCNMaterial) -> [SCNNode] {
        let middle = (near + far) / 2, half = (far - near) / 2
        let ring = HeadphoneModel.steps(44).map { t -> Step in
            let angle = (-0.42 + t * 1.6) * .pi
            let c = cos(angle), s = sin(angle), power = 2 / exponent
            return (middle + half * copysign(pow(abs(s), power), s), 1, (outer + inner) / 2 + (outer - inner) / 2 * copysign(pow(abs(c), power), c))
        }
        let floor = near + (far - near) * 0.35
        return [mesh(ring, material), mesh([(near + 0.012, 1, outer), (near + 0.012, 1, inner + 0.04)], material), mesh([(floor, 1, inner + 0.04), (floor, 1, 0.0001)], HeadphoneModel.hollow())]
    }

    func line(_ path: [(angle: Float, step: Step)], radius: Float, closed: Bool = false, _ material: SCNMaterial) -> SCNNode {
        HeadphoneModel.line(path.map { point($0.angle, $0.step) }, around: SIMD3(side * -0.9, 0, 0), radius: radius, closed: closed, material)
    }
}
