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
    public var alertSound: String
    public var label: String

    public init(alwaysOnTop: Bool = true,
                floatOverFullscreen: Bool = true,
                beepEnabled: Bool = true,
                beepCount: Int = 3,
                launchAtLogin: Bool = false,
                lastDuration: TimeInterval = 25 * 60,
                windowFrame: FrameRect? = nil,
                alertSound: String = "Ping",
                label: String = "") {
        self.alwaysOnTop = alwaysOnTop
        self.floatOverFullscreen = floatOverFullscreen
        self.beepEnabled = beepEnabled
        self.beepCount = beepCount
        self.launchAtLogin = launchAtLogin
        self.lastDuration = lastDuration
        self.windowFrame = windowFrame
        self.alertSound = alertSound
        self.label = label
    }

    /// Lenient decoding: every field falls back to its default when absent, so
    /// adding a new field never invalidates settings saved by an older build.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TimerSettings()
        alwaysOnTop         = try c.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? d.alwaysOnTop
        floatOverFullscreen = try c.decodeIfPresent(Bool.self, forKey: .floatOverFullscreen) ?? d.floatOverFullscreen
        beepEnabled         = try c.decodeIfPresent(Bool.self, forKey: .beepEnabled) ?? d.beepEnabled
        beepCount           = try c.decodeIfPresent(Int.self, forKey: .beepCount) ?? d.beepCount
        launchAtLogin       = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin
        lastDuration        = try c.decodeIfPresent(TimeInterval.self, forKey: .lastDuration) ?? d.lastDuration
        windowFrame         = try c.decodeIfPresent(FrameRect.self, forKey: .windowFrame) ?? d.windowFrame
        alertSound          = try c.decodeIfPresent(String.self, forKey: .alertSound) ?? d.alertSound
        label               = try c.decodeIfPresent(String.self, forKey: .label) ?? d.label
    }
}
