import AppKit
import BBCFrame
import ImageIO
import Metal
import GalaxianCore
import UniformTypeIdentifiers

/// Renders staged scenes to PNG files without opening a window (`GalaxianApp --snapshot <dir>`).
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        // The BBC frame at 2x: a 2048 x 1536 picture over the 128-pixel strip.
        let points = FrameLayout.logical
        let px = (w: 2048, h: 1664)
        let layout = FrameLayout.fit(points)
        scene.debugSetView(layout.picture.size, pixelHeight: layout.picture.height * 2)
        scene.stripRect = layout.strip
        scene.hostViewSize = points
        let frame = FrameData()

        func shoot(_ name: String) {
            scene.buildFrame(frame)
            frame.picturePx = layout.picturePixels(viewSize: points, targetWidth: px.w, targetHeight: px.h)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d), let cb = renderer.queue.makeCommandBuffer() else { return }
            renderer.render(frame, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8, bytesPerRow: px.w * 4, space: cs,
                                      bitmapInfo: info), let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        scene.debugAdvanceTitle(3)
        shoot("00_title")
        scene.displayMode = .micro
        shoot("10_title_micro")
        scene.displayMode = .modern
        scene.pressKey(5)
        shoot("01_high_scores")
        scene.pressKey(7)
        shoot("05_scoring")
        scene.pressKey(7)

        // First dive: the alien swarm sways while the Galaxip fires up into it
        scene.startGame()
        var pi = PlayerInput()
        pi.fire = true
        pi.dx = 0.35
        scene.debugPump(input: pi, seconds: 4.0)
        shoot("02_dive1")

        // A Flagship squadron peels off towards the Galaxip
        let e = scene.engine
        _ = e.launchTestMatriarchSquadron(at: Vec2(330, 300))
        pi.dx = -0.3
        scene.debugPump(input: pi, seconds: 0.8)
        shoot("03_squadron")
        scene.displayMode = .micro
        shoot("11_micro")
        scene.displayMode = .modern

        scene.debugPump(input: pi, seconds: 1.6)
        shoot("04_combat")
        scene.debugPause()
        shoot("12_pause")
    }
}
