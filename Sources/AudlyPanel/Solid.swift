import AppKit
import SceneKit

struct Solid {
    typealias Point = HeadphoneModel.Point
    let distance: (Point) -> Float

    static func ball(_ centre: Point, _ radius: Float) -> Solid {
        Solid { simd_length($0 - centre) - radius }
    }

    static func pebble(_ centre: Point, _ size: Point, exponent: Float = 2, turned: simd_quatf = .init(angle: 0, axis: Point(1, 0, 0))) -> Solid {
        let back = turned.inverse, least = size.min()
        return Solid { point in
            let p = simd_abs(back.act(point - centre)) / size
            if exponent == 2 { return (simd_length(p) - 1) * least }
            return (pow(pow(p.x, exponent) + pow(p.y, exponent) + pow(p.z, exponent), 1 / exponent) - 1) * least
        }
    }

    static func lens(_ centre: Point, radius: Float, half: Float, exponent: Float) -> Solid {
        Solid { point in
            let p = point - centre
            let q = SIMD2(simd_length(SIMD2(p.y, p.z)) / radius, abs(p.x) / half)
            return (pow(pow(q.x, exponent) + pow(q.y, exponent), 1 / exponent) - 1) * min(radius, half)
        }
    }

    static func rod(from start: Point, _ near: Float, to end: Point, _ far: Float) -> Solid {
        let along = end - start, length = simd_length_squared(along)
        let fall = near - far, lean = length - fall * fall
        return Solid { point in
            let from = point - start
            let y = simd_dot(from, along), z = y - length
            let across = simd_length_squared(from * length - along * y)
            let nearEnd = y * y * length, farEnd = z * z * length
            let edge = copysign(fall * fall, fall) * across
            if copysign(lean * farEnd, z) > edge { return (across + farEnd).squareRoot() / length - far }
            if copysign(lean * nearEnd, y) < edge { return (across + nearEnd).squareRoot() / length - near }
            return ((across * lean / length).squareRoot() + y * fall) / length - near
        }
    }

    static func horn(from start: Point, by bend: Point, to end: Point, _ near: Float, _ far: Float, taper: Float, blend: Float) -> Solid {
        let marks = HeadphoneModel.steps(14).map { t -> (Point, Float) in
            let left = 1 - t
            return (start * (left * left) + bend * (2 * left * t) + end * (t * t), far + (near - far) * pow(left, taper))
        }
        return zip(marks, marks.dropFirst()).map { rod(from: $0.0, $0.1, to: $1.0, $1.1) }.reduce(ball(start, near)) { $0.joined($1, blend: blend) }
    }

    static func puck(_ centre: Point, radius: Float, half: Float, round: Float) -> Solid {
        Solid { point in
            let p = point - centre
            let q = SIMD2(simd_length(SIMD2(p.y, p.z)) - radius + round, abs(p.x) - half + round)
            return simd_length(simd_max(q, .zero)) + min(q.max(), 0) - round
        }
    }

    static func hoop(_ centre: Point, radius: Float, tube: SIMD2<Float>) -> Solid {
        Solid { point in
            let p = point - centre
            let q = SIMD2(simd_length(SIMD2(p.y, p.z)) - radius, p.x) / tube
            return (simd_length(q) - 1) * tube.min()
        }
    }

    func joined(_ other: Solid, blend: Float) -> Solid {
        Solid { point in
            let a = distance(point), b = other.distance(point)
            let h = max(blend - abs(a - b), 0) / blend
            return min(a, b) - h * h * blend / 4
        }
    }

    func cut(_ other: Solid, blend: Float) -> Solid {
        Solid { point in
            let a = distance(point), b = -other.distance(point)
            let h = max(blend - abs(a - b), 0) / blend
            return max(a, b) + h * h * blend / 4
        }
    }

    func slope(_ point: Point) -> Point {
        let e: Float = 0.004
        let slope = Point(distance(point + Point(e, 0, 0)) - distance(point - Point(e, 0, 0)),
                          distance(point + Point(0, e, 0)) - distance(point - Point(0, e, 0)),
                          distance(point + Point(0, 0, e)) - distance(point - Point(0, 0, e))) / (2 * e)
        return simd_length(slope) > 0.0001 ? slope : Point(0, 1, 0)
    }

    func settle(_ point: Point) -> Point {
        var point = point
        for _ in 0..<3 {
            let slope = self.slope(point)
            point -= slope * distance(point) / simd_length_squared(slope)
        }
        return point
    }

    func surface(from start: Point, toward direction: Point) -> Point {
        let step = simd_normalize(direction)
        var point = start
        for _ in 0..<80 {
            let left = distance(point)
            if abs(left) < 0.0005 { break }
            point += step * left
        }
        return point
    }

    func node(side: Float, reach: Float = 1.6, cells: Int = 80, _ material: SCNMaterial) -> SCNNode {
        let block = 8, blocks = cells / block, count = cells + 1
        let cell = 2 * reach / Float(cells)
        func place(_ x: Int, _ y: Int, _ z: Int) -> Point { Point(Float(x), Float(y), Float(z)) * cell - Point(repeating: reach) }
        func index(_ x: Int, _ y: Int, _ z: Int) -> Int { (x * count + y) * count + z }
        var values = [Float](repeating: .nan, count: count * count * count)
        var owners = [Int32](repeating: -1, count: count * count * count)
        var points: [Point] = [], active: [(Int, Int, Int)] = []
        let margin = Float(block) * cell * 0.87 * 1.15
        for i in 0..<blocks { for j in 0..<blocks { for k in 0..<blocks {
            let (x, y, z) = (i * block, j * block, k * block)
            guard abs(distance(place(x, y, z) + Point(repeating: Float(block) * cell / 2))) < margin else { continue }
            active.append((x, y, z))
            for a in x...x + block { for b in y...y + block { for c in z...z + block where values[index(a, b, c)].isNaN {
                values[index(a, b, c)] = distance(place(a, b, c))
            } } }
        } } }
        let corners = [(0, 0, 0), (0, 0, 1), (0, 1, 0), (0, 1, 1), (1, 0, 0), (1, 0, 1), (1, 1, 0), (1, 1, 1)]
        let edges = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]
        for (x, y, z) in active {
            for a in x..<x + block { for b in y..<y + block { for c in z..<z + block {
                var sum = Point.zero, crossings: Float = 0
                for (from, to) in edges {
                    let p = corners[from], q = corners[to]
                    let near = values[index(a + p.0, b + p.1, c + p.2)], far = values[index(a + q.0, b + q.1, c + q.2)]
                    guard (near < 0) != (far < 0) else { continue }
                    let start = place(a + p.0, b + p.1, c + p.2), end = place(a + q.0, b + q.1, c + q.2)
                    sum += start + (end - start) * (near / (near - far))
                    crossings += 1
                }
                guard crossings > 0 else { continue }
                owners[index(a, b, c)] = Int32(points.count)
                points.append(settle(sum / crossings))
            } } }
        }
        var indices: [UInt32] = []
        func quad(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ flips: Bool) {
            let owned = [owners[a], owners[b], owners[c], owners[d]]
            guard owned.allSatisfy({ $0 >= 0 }) else { return }
            let o = owned.map(UInt32.init)
            indices += flips == (side > 0) ? [o[0], o[2], o[1], o[0], o[3], o[2]] : [o[0], o[1], o[2], o[0], o[2], o[3]]
        }
        for (x, y, z) in active {
            for a in max(x, 1)..<x + block { for b in max(y, 1)..<y + block { for c in max(z, 1)..<z + block {
                let here = values[index(a, b, c)] < 0
                if here != (values[index(a + 1, b, c)] < 0) { quad(index(a, b - 1, c - 1), index(a, b, c - 1), index(a, b, c), index(a, b - 1, c), !here) }
                if here != (values[index(a, b + 1, c)] < 0) { quad(index(a - 1, b, c - 1), index(a - 1, b, c), index(a, b, c), index(a, b, c - 1), !here) }
                if here != (values[index(a, b, c + 1)] < 0) { quad(index(a - 1, b - 1, c), index(a, b - 1, c), index(a, b, c), index(a - 1, b, c), !here) }
            } } }
        }
        let mirror = Point(side, 1, 1)
        return HeadphoneModel.geometry(points.map { $0 * mirror }, indices, normals: points.map { simd_normalize(slope($0)) * mirror }, material)
    }
}
