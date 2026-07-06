import Foundation

/// Codable rectangle so the core stays free of AppKit/CoreGraphics window types.
public struct FrameRect: Codable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public struct TimerSettings: Codable, Equatable {
    public var alwaysOnTop: Bool
    public var floatOverFullscreen: Bool
    public var beepEnabled: Bool
    public var beepCount: Int
    public var launchAtLogin: Bool
    public var lastDuration: TimeInterval
    public var windowFrame: FrameRect?

    public init(alwaysOnTop: Bool = true,
                floatOverFullscreen: Bool = true,
                beepEnabled: Bool = true,
                beepCount: Int = 5,
                launchAtLogin: Bool = false,
                lastDuration: TimeInterval = 25 * 60,
                windowFrame: FrameRect? = nil) {
        self.alwaysOnTop = alwaysOnTop
        self.floatOverFullscreen = floatOverFullscreen
        self.beepEnabled = beepEnabled
        self.beepCount = beepCount
        self.launchAtLogin = launchAtLogin
        self.lastDuration = lastDuration
        self.windowFrame = windowFrame
    }
}
