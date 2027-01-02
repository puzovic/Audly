import AppKit
import HeadphoneControl
import SceneKit

enum BudModels {
    typealias Point = HeadphoneModel.Point
    private static let left: (at: Point, turned: Point) = (Point(-0.78, 0.5, -0.1), Point(0, 1.18, 0))
    private static let right: (at: Point, turned: Point) = (Point(0.82, -0.42, 0.15), Point(0, -0.45, 0))

    static func xm4(look: Finish.Look) -> SCNNode {
        let body = HeadphoneModel.material(look.body, roughness: 0.55), dark = HeadphoneModel.groove(look)
        let copper = HeadphoneModel.material(NSColor(srgbRed: 0.78, green: 0.58, blue: 0.45, alpha: 1), roughness: 0.3, metalness: 1)
        let head = Solid.puck(Point(0.2, 0.2, -0.08), radius: 0.8, half: 0.34, round: 0.24)
        let solid = head.joined(.ball(Point(-0.1, -0.42, 0.22), 0.5), blend: 0.5)
            .joined(.rod(from: Point(-0.15, -0.2, 0.15), 0.42, to: Point(-0.6, -0.26, 0.3), 0.32), blend: 0.35)
        return Bud.pair(left: left, right: right) { bud in
            bud.add(solid, body)
            let centre = Point(0, 0.2, -0.08)
            bud.lathe([(-0.02, 0.665), (0.012, 0.655), (0.026, 0.6), (0.04, 0.4), (0.046, 0.2), (0.048, 0.0001)], from: Point(0.54, 0.2, -0.08), toward: Point(1, 0, 0), HeadphoneModel.plate(look.disc, roughness: 0.3))
            bud.ring(on: solid, centre: centre, radius: 0.675, dark)
            let aim = simd_normalize(Point(0.62, -0.5, 0.52)), foot = Point(0.1, -0.5, 0.36)
            bud.lathe([(0, 0.17), (0.3, 0.17), (0.325, 0.16), (0.33, 0.145)], from: foot, toward: aim, copper)
            bud.lathe([(0.33, 0.145), (0.318, 0.11), (0.31, 0.1)], from: foot, toward: aim, copper)
            bud.lathe([(0.312, 0.1), (0.312, 0.0001)], from: foot, toward: aim, HeadphoneModel.hollow())
            bud.lathe([(0.3, 0.05), (0.325, 0.045), (0.328, 0.0001)], from: foot, toward: aim, copper)
            bud.patch(on: solid, toward: Point(0.75, 0.62, -0.3), from: centre, size: SIMD2(0.13, 0.028), turned: -0.4, exponent: 3, dark)
            bud.tip(at: Point(-0.72, -0.28, 0.33), toward: Point(-1, -0.08, 0.2), radius: 0.44, length: 0.62, stem: body, HeadphoneModel.material(look.cushion, roughness: 0.8))
        }
    }

    static func xm6(look: Finish.Look) -> SCNNode {
        let body = HeadphoneModel.material(look.body, roughness: 0.6), dark = HeadphoneModel.groove(look)
        let turn = simd_quatf(angle: 0.26, axis: Point(1, 0, 0))
        let front = Solid.pebble(Point(0.12, 0.04, 0), Point(0.58, 0.9, 0.58), exponent: 2.35, turned: turn)
        let solid = front.joined(.pebble(Point(-0.25, -0.03, 0.06), Point(0.55, 0.74, 0.53), exponent: 2.1, turned: turn), blend: 0.25)
            .joined(.rod(from: Point(-0.3, -0.15, 0.15), 0.42, to: Point(-0.72, -0.2, 0.26), 0.3), blend: 0.3)
        let mesh = HeadphoneModel.material(look.metal.blended(withFraction: 0.12, of: .black) ?? look.metal, roughness: 0.55, metalness: 0.55)
        return Bud.pair(left: left, right: right) { bud in
            bud.add(solid, body)
            bud.belt(on: solid, x: -0.12, bend: { 0.06 * cos($0) }, dark)
            bud.patch(on: solid, toward: Point(0.72, 0.72, -0.14), size: SIMD2(0.19, 0.14), rim: dark, mesh)
            bud.patch(on: solid, toward: Point(0.72, -0.7, 0.17), size: SIMD2(0.19, 0.14), rim: dark, mesh)
            bud.tip(at: Point(-0.8, -0.2, 0.28), toward: Point(-1, -0.06, 0.16), radius: 0.42, length: 0.6, stem: dark, HeadphoneModel.material(look.cushion, roughness: 0.8))
        }
    }

    static func c700(look: Finish.Look) -> SCNNode {
        let body = HeadphoneModel.material(look.body, roughness: 0.6), dark = HeadphoneModel.groove(look)
        let solid = Solid.lens(Point(0.05, 0.14, -0.1), radius: 0.82, half: 0.66, exponent: 2.3)
            .joined(.ball(Point(-0.02, -0.5, 0.32), 0.42), blend: 0.6)
            .joined(.rod(from: Point(-0.2, -0.18, 0.12), 0.5, to: Point(-0.66, -0.26, 0.32), 0.34), blend: 0.35)
            .cut(Solid { 0.56 - $0.x }, blend: 0.16)
        return Bud.pair(left: left, right: right) { bud in
            bud.add(solid, body)
            bud.lathe([(-0.03, 0.575), (0.012, 0.572), (0.026, 0.55), (0.036, 0.4), (0.042, 0.2), (0.044, 0.0001)], from: Point(0.56, 0.16, -0.12), toward: Point(1, 0, 0), HeadphoneModel.plate(look.disc, roughness: 0.45))
            bud.ring(on: solid, centre: Point(0, 0.16, -0.12), radius: 0.59, dark)
            bud.belt(on: solid, x: -0.2, centre: SIMD2(0, 0), dark)
            bud.patch(on: solid, toward: Point(0.6, -0.72, 0.5), from: Point(0, -0.15, 0.05), size: SIMD2(0.2, 0.15), turned: 0.4, dark)
            bud.tip(at: Point(-0.72, -0.27, 0.34), toward: Point(-1, -0.05, 0.18), radius: 0.54, length: 0.78, stem: body, HeadphoneModel.material(look.cushion, roughness: 0.75))
        }
    }

    static func c510(look: Finish.Look) -> SCNNode {
        let body = HeadphoneModel.material(look.body, roughness: 0.55), dark = HeadphoneModel.groove(look)
        let solid = Solid.lens(Point(0.05, 0.12, -0.1), radius: 0.76, half: 0.6, exponent: 2.2)
            .joined(.ball(Point(-0.05, -0.3, 0.32), 0.44), blend: 0.7)
            .joined(.rod(from: Point(-0.2, -0.15, 0.15), 0.48, to: Point(-0.68, -0.22, 0.34), 0.34), blend: 0.4)
            .cut(Solid { 0.5 - $0.x }, blend: 0.14)
        let light = (look.body.usingColorSpace(.sRGB)?.brightnessComponent ?? 0) > 0.4
        let tip = HeadphoneModel.material(light ? look.cushion.blended(withFraction: 0.75, of: .white) ?? look.cushion : look.cushion, roughness: 0.55)
        return Bud.pair(left: left, right: right) { bud in
            bud.add(solid, body)
            bud.lathe([(-0.03, 0.565), (0.012, 0.562), (0.026, 0.54), (0.034, 0.4), (0.04, 0.2), (0.042, 0.0001)], from: Point(0.5, 0.14, -0.12), toward: Point(1, 0, 0), HeadphoneModel.plate(look.disc, roughness: 0.4))
            bud.ring(on: solid, centre: Point(0, 0.14, -0.12), radius: 0.578, dark)
            bud.belt(on: solid, x: -0.16, dark)
            bud.patch(on: solid, toward: Point(0.62, -0.66, 0.3), size: SIMD2(0.075, 0.028), turned: 0.3, exponent: 3, dark)
            bud.patch(on: solid, toward: Point(0.35, 0.86, 0.1), size: SIMD2(0.075, 0.028), exponent: 3, dark)
            bud.tip(at: Point(-0.74, -0.23, 0.36), toward: Point(-1, -0.04, 0.18), radius: 0.48, length: 0.74, stem: body, tip)
        }
    }

    static func linkBudsS(look: Finish.Look) -> SCNNode {
        let shade = look.body.blended(withFraction: 0.22, of: .black) ?? look.body
        let body = HeadphoneModel.material(shade, roughness: 0.65), dark = HeadphoneModel.groove(look)
        let cap = Solid.lens(Point(0.16, 0.2, -0.12), radius: 0.81, half: 0.56, exponent: 2.5).cut(Solid { $0.x + 0.26 }, blend: 0.08)
        let lobe = Solid.ball(Point(-0.08, -0.32, 0.3), 0.51)
            .joined(.lens(Point(-0.2, 0.14, -0.06), radius: 0.68, half: 0.26, exponent: 2.4), blend: 0.2)
            .joined(.rod(from: Point(-0.2, -0.28, 0.3), 0.36, to: Point(-0.72, -0.28, 0.38), 0.27), blend: 0.3)
        return Bud.pair(left: left, right: right) { bud in
            bud.add(cap, HeadphoneModel.material(look.disc, roughness: 0.35))
            bud.add(lobe, body)
            bud.patch(on: lobe, toward: Point(0.72, -0.3, 0.6), from: Point(-0.08, -0.32, 0.3), size: SIMD2(0.17, 0.17), dark)
            bud.tip(at: Point(-0.74, -0.28, 0.39), toward: Point(-1, 0, 0.12), radius: 0.51, length: 0.74, stem: body, HeadphoneModel.material(look.cushion, roughness: 0.7))
        }
    }

    static func linkBudsOpen(look: Finish.Look) -> SCNNode {
        let body = HeadphoneModel.material(look.body, roughness: 0.6), dark = HeadphoneModel.groove(look)
        let solid = Solid.horn(from: Point(0.2, 0, -0.2), by: Point(0.14, 0.98, -0.24), to: Point(0.02, 1.2, 0.36), 0.7, 0.145, taper: 1.9, blend: 0.08)
            .joined(.rod(from: Point(0, -0.12, -0.05), 0.4, to: Point(-0.56, -0.22, 0.2), 0.17), blend: 0.3)
        let hoop = Solid.hoop(Point(-0.62, -0.46, 0.5), radius: 0.42, tube: SIMD2(0.21, 0.27))
        return Bud.pair(left: (Point(-0.72, 0.3, -0.1), Point(0, 1.3, 0)), right: (Point(0.8, -0.6, 0.15), Point(0, -0.75, 0))) { bud in
            bud.add(solid, body)
            bud.add(hoop, HeadphoneModel.material(look.cushion, roughness: 0.7))
            bud.lathe([(-0.2, 0.24), (-0.2, 0.33), (0.17, 0.34), (0.19, 0.32), (0.19, 0.2), (0.17, 0.17), (-0.18, 0.15), (-0.2, 0.17), (-0.2, 0.24)], from: Point(-0.62, -0.46, 0.5), toward: Point(1, 0, 0),
                      HeadphoneModel.material(look.disc, roughness: 0.2))
            bud.patch(on: solid, toward: Point(1, 0, 0), from: Point(0.2, 0, -0.2), size: SIMD2(0.085, 0.045), turned: -0.6, exponent: 3, dark)
        }
    }

    static func linkBudsClip(look: Finish.Look) -> SCNNode {
        let shine = HeadphoneModel.material(look.body, roughness: 0.3), dark = HeadphoneModel.groove(look)
        let gold = HeadphoneModel.material(NSColor(srgbRed: 0.85, green: 0.7, blue: 0.4, alpha: 1), roughness: 0.3, metalness: 1)
        let ball = Solid.ball(Point(-0.32, 0.62, 0), 0.47)
        let barrel = Solid.pebble(Point(-0.2, -0.5, 0), Point(0.64, 0.47, 0.5), exponent: 2.5, turned: simd_quatf(angle: 0.12, axis: Point(0, 0, 1)))
        return Bud.pair(left: (Point(-0.85, 0.42, -0.1), Point(0, 0.75, 0.15)), right: (Point(0.85, -0.42, 0.1), Point(0, -0.75, -0.1))) { bud in
            bud.add(ball, shine)
            bud.add(barrel, shine)
            let path = HeadphoneModel.steps(48).map { t -> (x: Float, y: Float, half: Float, depth: Float) in
                let angle = -0.62 + t * 3.45
                return (-0.02 + 0.78 * sin(angle), 0.18 + 0.92 * cos(angle) * (angle > .pi / 2 ? 0.85 : 1), 0.07, 0.19)
            }
            bud.node.addChildNode(HeadphoneModel.strap(path, side: bud.side, exponent: 3, rounding: 0.07, shine))
            bud.belt(on: ball, x: -0.42, centre: SIMD2(0.62, 0), dark)
            bud.patch(on: ball, toward: Point(-0.9, -0.25, 0.42), from: Point(-0.32, 0.62, 0), size: SIMD2(0.16, 0.22), lift: 0.004, dark)
            for (z, paint) in [(Float(0.24), gold), (-0.08, gold)] {
                bud.patch(on: barrel, toward: Point(-0.45, 0.7, z), from: Point(-0.2, -0.5, 0), size: SIMD2(0.035, 0.035), paint)
            }
        }
    }
}
