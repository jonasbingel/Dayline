import AppKit

// Renders Resources/AppIcon.svg into an .iconset with every size macOS wants. Run via: ./build.sh icon
@main enum MakeIcon {
    static func main() {
        let args = CommandLine.arguments
        guard args.count == 3, let svg = NSImage(contentsOfFile: args[1]) else {
            print("usage: MakeIcon <AppIcon.svg> <out.iconset>")
            exit(1)
        }
        let out = URL(fileURLWithPath: args[2])
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = points * scale
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                NSGraphicsContext.current?.imageInterpolation = .high
                svg.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
                NSGraphicsContext.restoreGraphicsState()
                let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
                guard let png = rep.representation(using: .png, properties: [:]),
                      (try? png.write(to: out.appendingPathComponent(name))) != nil else { exit(1) }
            }
        }
    }
}
