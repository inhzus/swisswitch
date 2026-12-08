import AppKit

/// App icons pre-rendered once at the exact size they're shown.
///
/// `NSRunningApplication.icon` holds large representations; handing one to SwiftUI
/// makes it resample the icon on every frame the HUD or preview redraws.
@MainActor
enum IconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(for app: NSRunningApplication, points: CGFloat) -> NSImage? {
        let key = "\(UsageStore.id(of: app))@\(points)"
        if let hit = cache[key] { return hit }
        guard let source = app.icon else { return nil }
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let pixels = Int((points * scale).rounded())
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep)
        else { return source }
        // The context's coordinates are the rep's pixels, so draw in pixels and
        // only then give the rep its size in points.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        source.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let size = NSSize(width: points, height: points)
        rep.size = size
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        cache[key] = image
        return image
    }
}
