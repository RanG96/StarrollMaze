import Foundation
import SpriteKit
import Metal
import ImageIO
import UniformTypeIdentifiers
import simd
let source = try String(contentsOfFile: "BalanceMaze/MazeScene.swift", encoding: .utf8)
let shader = source.components(separatedBy: "private static let rollingShader = \"\"\"")[1].components(separatedBy: "\"\"\"")[0]
guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { fatalError("No Metal device") }
let scene = SKScene(size: CGSize(width: 256, height: 256)); scene.backgroundColor = .clear
let imageSource = CGImageSourceCreateWithURL(URL(fileURLWithPath: "BalanceMaze/Assets.xcassets/BallCandy.imageset/BallCandy.png") as CFURL, nil)!
let node = SKSpriteNode(texture: SKTexture(cgImage: CGImageSourceCreateImageAtIndex(imageSource, 0, nil)!))
node.size = CGSize(width: 240, height: 240); node.position = CGPoint(x: 128, y: 128)
let uniform = SKUniform(name: "u_roll", vectorFloat4: SIMD4(0, 0, 0, 1))
node.shader = SKShader(source: shader, uniforms: [uniform]); scene.addChild(node)
let renderer = SKRenderer(device: device); renderer.scene = scene
let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 256, height: 256, mipmapped: false)
desc.usage = [.renderTarget, .shaderRead]; desc.storageMode = .shared
var renderedFrames = Set<Data>()
for frame in 0..<3 {
    let angle = Float(frame) * 0.7
    uniform.vectorFloat4Value = SIMD4(0, sin(angle/2), 0, cos(angle/2))
    let texture = device.makeTexture(descriptor: desc)!
    let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = texture
    pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
    let command = queue.makeCommandBuffer()!
    renderer.update(atTime: Double(frame)/60)
    renderer.render(withViewport: CGRect(x: 0, y: 0, width: 256, height: 256), commandBuffer: command, renderPassDescriptor: pass)
    command.commit(); command.waitUntilCompleted()
    precondition(command.error == nil, "Shader rendering failed")
    var bytes = [UInt8](repeating: 0, count: 256*256*4)
    texture.getBytes(&bytes, bytesPerRow: 256*4, from: MTLRegionMake2D(0, 0, 256, 256), mipmapLevel: 0)
    precondition(bytes[(128*256+128)*4+3] > 200, "Sphere did not render")
    renderedFrames.insert(Data(bytes))
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    let image = CGImage(width: 256, height: 256, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 1024,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)], provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    let output = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "/tmp/migong-roll-\(frame).png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(output, image, nil); precondition(CGImageDestinationFinalize(output))
}
precondition(renderedFrames.count == 3, "Different sphere orientations must render differently")
print("PASS: actual SpriteKit sphere shader rendered three orientations with Metal, without a simulator")
