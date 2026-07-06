import AppKit

// Executable entry point runs on the main thread; assert main-actor isolation
// so we can touch AppKit and our @MainActor types directly.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // No Dock icon; behaves like an LSUIElement agent even from `swift run`.
    app.setActivationPolicy(.accessory)
    app.run()
}
