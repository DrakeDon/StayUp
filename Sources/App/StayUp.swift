import SwiftUI

@main
struct StayUp: App {
    @StateObject private var model = Model()

    init() {
        #if PREVIEW_BUILD
        if CommandLine.arguments.contains("--render-preview") {
            let _ = NSApplication.shared
            let fixture = Model()
            let state = CommandLine.arguments.last ?? "active"
            fixture.preview(state)
            let view = NSHostingView(rootView: Panel(model: fixture)
                .background(Color(nsColor: .windowBackgroundColor)))
            view.frame = NSRect(origin: .zero, size: view.fittingSize)
            view.layoutSubtreeIfNeeded()
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
                pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
            bitmap.size = view.bounds.size
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let image = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
            do { try image.write(to: URL(fileURLWithPath: "StayUp-\(state).png")) } catch { exit(1) }
            exit(0)
        }
        #endif
    }

    var body: some Scene {
        MenuBarExtra {
            Panel(model: model)
        } label: {
            Image(systemName: model.report.running
                ? (model.report.paused == nil ? "sun.max.fill" : "pause.circle.fill") : "moon.stars")
                .accessibilityLabel("StayUp")
        }
        .menuBarExtraStyle(.window)
    }
}
