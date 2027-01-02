import AppKit
import HeadphoneControl
import HeadphoneLink
import SceneKit

extension Finish {
    fileprivate static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
    }

    var look: Look {
        switch self {
        case .black: return Look(body: Self.rgb(48, 51, 53), disc: Self.rgb(56, 60, 62), cushion: Self.rgb(38, 40, 42), metal: Self.rgb(120, 118, 116),
                                 lightStage: Self.rgb(214, 217, 219), darkStage: Self.rgb(70, 75, 79))
        case .silver: return Look(body: Self.rgb(200, 200, 197), disc: Self.rgb(208, 208, 205), cushion: Self.rgb(186, 186, 183), metal: Self.rgb(214, 210, 204),
                                  lightStage: Self.rgb(219, 222, 217), darkStage: Self.rgb(66, 70, 69))
        case .blue: return Look(body: Self.rgb(50, 65, 82), disc: Self.rgb(58, 74, 92), cushion: Self.rgb(42, 54, 68), metal: Self.rgb(128, 136, 146),
                                lightStage: Self.rgb(199, 209, 219), darkStage: Self.rgb(58, 73, 90))
        case .pink: return Look(body: Self.rgb(208, 190, 190), disc: Self.rgb(212, 194, 194), cushion: Self.rgb(194, 176, 176), metal: Self.rgb(214, 160, 128),
                                lightStage: Self.rgb(227, 214, 212), darkStage: Self.rgb(88, 73, 73))
        case .sandstone: return Look(body: Self.rgb(172, 161, 150), disc: Self.rgb(176, 165, 155), cushion: Self.rgb(156, 145, 135), metal: Self.rgb(206, 198, 188),
                                     lightStage: Self.rgb(221, 213, 206), darkStage: Self.rgb(80, 72, 66))
        case .olive: return Look(body: Self.rgb(126, 129, 115), disc: Self.rgb(131, 134, 119), cushion: Self.rgb(112, 115, 102), metal: Self.rgb(204, 200, 188),
                                 lightStage: Self.rgb(213, 215, 205), darkStage: Self.rgb(66, 69, 59))
        }
    }

    func look(for shape: Model.Shape) -> Look {
        var look = self.look
        func paint(_ body: NSColor, _ disc: NSColor, _ cushion: NSColor) { (look.body, look.disc, look.cushion) = (body, disc, cushion) }
        switch (self, shape) {
        case (.blue, .onEar): paint(Self.rgb(100, 117, 142), Self.rgb(104, 121, 146), Self.rgb(94, 110, 134))
        case (.blue, .c510): paint(Self.rgb(158, 190, 204), Self.rgb(170, 201, 214), Self.rgb(186, 208, 218))
        case (.blue, .linkBudsS): paint(Self.rgb(76, 100, 152), Self.rgb(100, 126, 180), Self.rgb(86, 112, 176))
        case (.blue, .c700), (.blue, .linkBudsClip): paint(Self.rgb(186, 192, 226), Self.rgb(194, 200, 232), Self.rgb(150, 146, 206))
        case (.sandstone, .c510): paint(Self.rgb(214, 214, 148), Self.rgb(222, 222, 158), Self.rgb(226, 226, 190))
        case (.sandstone, .linkBudsS), (.sandstone, .linkBudsClip): paint(Self.rgb(206, 196, 180), Self.rgb(212, 203, 188), Self.rgb(196, 186, 170))
        case (.pink, .ch720): paint(Self.rgb(228, 206, 212), Self.rgb(222, 200, 206), Self.rgb(218, 194, 201))
        case (.silver, .ch720), (.silver, .ultWear), (.silver, .c700), (.silver, .c510), (.silver, .linkBudsS), (.silver, .linkBudsOpen):
            paint(Self.rgb(218, 218, 217), Self.rgb(224, 224, 223), Self.rgb(206, 206, 205))
        default: break
        }
        return look
    }
}

final class HeadphoneScene {
    let scene = SCNScene()
    let camera = SCNNode()
    let turntable = SCNNode()
    static let restAngle: CGFloat = 0.62

    init(finish: Finish, shape: Model.Shape) {
        let look = finish.look(for: shape)
        let model: SCNNode
        let height: CGFloat, scale: Float
        switch shape {
        case .overEar: (model, height, scale) = (HeadphoneModel.node(look: look), 0.56, 1)
        case .onEar: (model, height, scale) = (OnEarModel.node(look: look), 0, 0.53)
        case .earbuds: (model, height, scale) = (EarbudsModel.node(look: look), -0.15, 1.18)
        case .xm5: (model, height, scale) = (XM5Model.node(look: look), 0.3, 1.03)
        case .ch720: (model, height, scale) = (CH720Model.node(look: look), 0.03, 1)
        case .ultWear: (model, height, scale) = (UltWearModel.node(look: look), 0.18, 1.03)
        case .xm4Buds: (model, height, scale) = (BudModels.xm4(look: look), 0, 1.15)
        case .xm6Buds: (model, height, scale) = (BudModels.xm6(look: look), 0, 1.15)
        case .c700: (model, height, scale) = (BudModels.c700(look: look), 0, 1.15)
        case .c510: (model, height, scale) = (BudModels.c510(look: look), 0, 1.15)
        case .linkBudsS: (model, height, scale) = (BudModels.linkBudsS(look: look), 0, 1.15)
        case .linkBudsOpen: (model, height, scale) = (BudModels.linkBudsOpen(look: look), 0.04, 1.07)
        case .linkBudsClip: (model, height, scale) = (BudModels.linkBudsClip(look: look), 0, 1.15)
        }
        model.position = SCNVector3(0, height, 0)
        model.simdScale = SIMD3(repeating: scale)
        turntable.addChildNode(model)
        turntable.eulerAngles.y = Self.restAngle
        scene.rootNode.addChildNode(turntable)

        let lens = SCNCamera()
        lens.fieldOfView = 22
        lens.zNear = 1
        lens.zFar = 40
        lens.wantsHDR = false
        camera.camera = lens
        camera.position = SCNVector3(0, 1.7, 12.3)
        camera.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(camera)

        scene.lightingEnvironment.contents = Self.studio
        scene.lightingEnvironment.intensity = 1.8
        let key = SCNLight()
        key.type = .directional
        key.intensity = 480
        key.shadowBias = 4
        key.castsShadow = true
        key.shadowRadius = 8
        key.shadowSampleCount = 16
        key.shadowColor = NSColor(white: 0, alpha: 0.45)
        key.shadowMapSize = CGSize(width: 1024, height: 1024)
        key.orthographicScale = 4
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.position = SCNVector3(-3.5, 6, 6)
        keyNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(keyNode)
        let rim = SCNLight()
        rim.type = .directional
        rim.intensity = 900
        let rimNode = SCNNode()
        rimNode.light = rim
        rimNode.position = SCNVector3(4, 5, -6)
        rimNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(rimNode)
    }

    func picture(size: CGSize) -> NSImage {
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }

    private static let studio: NSImage = {
        let size = NSSize(width: 512, height: 256)
        let image = NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: [NSColor(white: 0.3, alpha: 1), NSColor(white: 0.5, alpha: 1), NSColor(white: 0.74, alpha: 1)])!.draw(in: rect, angle: 90)
            func softbox(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ level: CGFloat) {
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowBlurRadius = 26
                shadow.shadowColor = NSColor(white: 1, alpha: level)
                shadow.shadowOffset = NSSize(width: 1000, height: 0)
                shadow.set()
                NSColor.white.setFill()
                NSBezierPath(roundedRect: NSRect(x: x - 1000, y: y, width: w, height: h), xRadius: 12, yRadius: 12).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            softbox(120, 186, 270, 60, 1)
            softbox(18, 96, 34, 110, 0.95)
            softbox(300, 100, 26, 96, 0.8)
            softbox(430, 110, 50, 80, 0.7)
            return true
        }
        return image
    }()
}
