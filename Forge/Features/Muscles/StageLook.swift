import SceneKit
import SwiftUI
import ForgeCore

/// Light and materials of the 3D stage. Everything is made once and shared by all figures and machines.
@MainActor
enum StageLook {
    // MARK: Light

    /// A dark studio with soft boxes: what steel and cushions reflect.
    static let studio: CGImage? = {
        let width = 512, height = 256
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func fill(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
        context.setFillColor(fill(0.13, 0.14, 0.16))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // The ceiling is a little brighter than the floor.
        if let sky = CGGradient(colorsSpace: space, colors: [fill(0.10, 0.11, 0.12), fill(0.42, 0.45, 0.49)] as CFArray, locations: [0.35, 1]) {
            context.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: height), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        // Soft boxes: centre, size and brightness, as parts of the picture.
        for box in [(0.36, 0.74, 0.20, 0.26, 1.0), (0.66, 0.60, 0.05, 0.46, 0.95), (0.93, 0.58, 0.05, 0.46, 0.85), (0.14, 0.55, 0.07, 0.30, 0.55)] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] {
            for step in 0..<10 {
                let grow = 1 + CGFloat(9 - step) * 0.05, w = box.2 * CGFloat(width) * grow, h = box.3 * CGFloat(height) * grow
                context.setFillColor(fill(0.95, 0.98, 1, box.4 * (step == 9 ? 0.9 : 0.10)))
                let rect = CGRect(x: box.0 * CGFloat(width) - w / 2, y: box.1 * CGFloat(height) - h / 2, width: w, height: h)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: min(w, h) * 0.2, cornerHeight: min(w, h) * 0.2, transform: nil))
                context.fillPath()
            }
        }
        return context.makeImage()
    }()

    /// One soft key light with the only shadow, and two thin lights from behind that draw the outline.
    static func light(_ scene: SCNScene, reach: Float) {
        scene.lightingEnvironment.contents = studio
        scene.lightingEnvironment.intensity = 1.25
        func add(_ intensity: CGFloat, _ color: UIColor, from position: SCNVector3) -> SCNLight {
            let node = SCNNode(), light = SCNLight()
            light.type = .directional
            light.intensity = intensity
            light.color = color
            node.light = light
            node.position = position
            node.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(node)
            return light
        }
        let key = add(1150, UIColor(red: 1, green: 0.97, blue: 0.93, alpha: 1), from: SCNVector3(-2.0, 3.3, 2.6))
        key.castsShadow = true
        key.shadowMode = .forward
        key.shadowMapSize = CGSize(width: 1024, height: 1024)
        key.shadowSampleCount = 8
        key.shadowRadius = 3
        key.shadowColor = UIColor(white: 0, alpha: 0.55)
        key.shadowBias = 4
        key.automaticallyAdjustsShadowProjection = false
        key.orthographicScale = CGFloat(reach)
        key.zNear = 1
        key.zFar = 9
        _ = add(900, UIColor(red: 0.82, green: 0.89, blue: 0.97, alpha: 1), from: SCNVector3(2.6, 1.6, -2.3))
        _ = add(700, UIColor(red: 0.87, green: 0.91, blue: 0.97, alpha: 1), from: SCNVector3(-2.6, 1.2, -2.1))
    }

    /// Takes the shadow of everything that stands on it and is invisible itself.
    static func ground(at height: Float) -> SCNNode {
        let plane = SCNPlane(width: 6, height: 6)
        let material = SCNMaterial()
        material.lightingModel = .shadowOnly
        material.writesToDepthBuffer = false
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -.pi / 2
        node.position.y = height - 0.001
        node.renderingOrder = -2
        node.castsShadow = false
        return node
    }

    // MARK: Body

    /// `level`: how much a muscle takes part. `effort`: how hard it works at this moment of the movement. `glow`: chosen by the user.
    private static let muscleShader = """
    #pragma arguments
    float level;
    float effort;
    float glow;
    #pragma body
    float3 grey = _surface.diffuse.rgb;
    float shade = clamp(dot(grey, float3(0.333)) * 4.2, 0.0, 1.0);
    float3 strong = mix(float3(0.16, 0.29, 0.010), float3(0.54, 0.86, 0.034), shade);
    float3 weak = mix(float3(0.075, 0.12, 0.018), float3(0.25, 0.37, 0.04), shade);
    float3 act = mix(weak, strong, smoothstep(0.45, 0.95, level));
    float amount = smoothstep(0.0, 0.42, level);
    _surface.diffuse.rgb = mix(grey, act * mix(0.42, 1.0, effort), amount);
    float edge = pow(1.0 - clamp(dot(normalize(_surface.view), normalize(_surface.normal)), 0.0, 1.0), 3.2);
    _surface.emission.rgb += float3(0.50, 0.58, 0.66) * edge * 0.20 * shade + act * amount * (0.03 + 0.22 * effort * effort) + float3(0.10) * glow;
    """
    private static let plainShader = """
    #pragma body
    float shade = clamp(dot(_surface.diffuse.rgb, float3(0.333)) * 4.2, 0.0, 1.0);
    float edge = pow(1.0 - clamp(dot(normalize(_surface.view), normalize(_surface.normal)), 0.0, 1.0), 3.2);
    _surface.emission.rgb += float3(0.50, 0.58, 0.66) * edge * 0.20 * shade;
    """

    static func muscle(fibres: CGImage?) -> SCNMaterial {
        let material = body(UIColor(red: 0.475, green: 0.498, blue: 0.53, alpha: 1), roughness: 0.52, fibres: fibres)
        material.shaderModifiers = [.surface: muscleShader]
        for key in ["level", "glow"] { material.setValue(Float(0), forKey: key) }
        material.setValue(Float(1), forKey: "effort")
        return material
    }
    static func neutral(_ tissue: AnatomyModel.Tissue, fibres: CGImage?) -> SCNMaterial {
        let material: SCNMaterial = switch tissue {
        case .muscle, .neutral: body(UIColor(red: 0.42, green: 0.44, blue: 0.47, alpha: 1), roughness: 0.62, fibres: fibres)
        case .tendon: body(UIColor(red: 0.66, green: 0.68, blue: 0.69, alpha: 1), roughness: 0.5, fibres: fibres)
        case .bone: body(UIColor(red: 0.49, green: 0.50, blue: 0.52, alpha: 1), roughness: 0.66, fibres: nil)
        case .skin: body(UIColor(red: 0.34, green: 0.36, blue: 0.385, alpha: 1), roughness: 0.6, fibres: nil)
        }
        material.shaderModifiers = [.surface: plainShader]
        return material
    }
    private static func body(_ color: UIColor, roughness: CGFloat, fibres: CGImage?) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = roughness
        material.metalness.contents = 0.0
        if let fibres {
            material.multiply.contents = fibres
            material.multiply.wrapS = .repeat
            material.multiply.wrapT = .repeat
            material.multiply.mipFilter = .linear
            material.multiply.maxAnisotropy = 8
        }
        return material
    }

    // MARK: Equipment

    private static var made: [String: SCNMaterial] = [:]
    static func equipment(_ look: EquipmentModels.Look) -> SCNMaterial {
        switch look {
        case .frame: solid("frame", UIColor(red: 0.20, green: 0.22, blue: 0.245, alpha: 1), 0.42, 0.35)
        case .steel: solid("steel", UIColor(red: 0.79, green: 0.81, blue: 0.83, alpha: 1), 0.22, 0.95)
        case .plastic: solid("plastic", UIColor(red: 0.13, green: 0.14, blue: 0.155, alpha: 1), 0.55, 0)
        case .rubber: solid("rubber", UIColor(white: 0.08, alpha: 1), 0.9, 0)
        case .grip: solid("grip", UIColor(white: 0.10, alpha: 1), 0.82, 0)
        case .pad: solid("pad", UIColor(red: 0.135, green: 0.145, blue: 0.16, alpha: 1), 0.5, 0)
        case .padEdge: solid("padEdge", UIColor(white: 0.065, alpha: 1), 0.8, 0)
        case .accent: solid("accent", UIColor(Color.stageAccent), 0.45, 0)
        case .plate: solid("plate", UIColor(red: 0.23, green: 0.25, blue: 0.27, alpha: 1), 0.5, 0.5)
        case .plateEdge: solid("plateEdge", UIColor(red: 0.50, green: 0.53, blue: 0.56, alpha: 1), 0.5, 0.3)
        case .hole: solid("hole", UIColor(white: 0.02, alpha: 1), 0.9, 0)
        }
    }
    /// Plates that the set moves.
    static var liftedPlate: SCNMaterial { solid("liftedPlate", UIColor(red: 0.42, green: 0.45, blue: 0.48, alpha: 1), 0.42, 0.55) }
    static func gear(_ look: ExerciseMotions.Look) -> SCNMaterial {
        switch look {
        case .steel: equipment(.steel)
        case .dark: equipment(.frame)
        case .pad: solid("gearPad", UIColor(red: 0.25, green: 0.27, blue: 0.29, alpha: 1), 0.6, 0)
        case .cable: solid("cable", UIColor(red: 0.60, green: 0.63, blue: 0.65, alpha: 1), 0.4, 0.6)
        }
    }
    private static func solid(_ name: String, _ color: UIColor, _ roughness: CGFloat, _ metalness: CGFloat) -> SCNMaterial {
        if let material = made[name] { return material }
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = roughness
        material.metalness.contents = metalness
        made[name] = material
        return material
    }
}
