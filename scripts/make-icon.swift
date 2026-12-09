import AppKit

// Render the supplied vector artwork into a macOS icon, keeping its colors and proportions.
let output = CommandLine.arguments[1]
let source = URL(fileURLWithPath: "Resources/AppIcon.svg")
guard let artwork = NSImage(contentsOf: source),
      let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fputs("Could not load AppIcon.svg or create the icon canvas.\n", stderr)
    exit(1)
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high
context.cgContext.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
let bounds = NSRect(x: 48, y: 48, width: 928, height: 928)
NSBezierPath(roundedRect: bounds, xRadius: 210, yRadius: 210).addClip()
artwork.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Could not encode the icon PNG.\n", stderr)
    exit(1)
}
try png.write(to: URL(fileURLWithPath: output))
