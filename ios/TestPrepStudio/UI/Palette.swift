import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255, opacity: opacity)
    }
    /// One colour for light mode and another for dark.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
    }
}

/// Colours follow the web app.
enum Palette {
    static let bg = Color(light: 0xf4f6fa, dark: 0x0d0f13)
    static let card = Color(light: 0xffffff, dark: 0x171a21)
    static let track = Color(light: 0xedf0f5, dark: 0x252a34)
    static let edge = Color(light: 0xe3e7ee, dark: 0x323640)
    static let text = Color(light: 0x0f172a, dark: 0xf1f5f9)
    static let muted = Color(light: 0x566378, dark: 0xa7b0be)
    static let main = Color(light: 0x0f172a, dark: 0xf1f5f9)
    static let mainEdge = Color(light: 0x475569, dark: 0x94a3b8)
    static let mainInk = Color(light: 0xffffff, dark: 0x0a0e1a)
    static let accent = Color(light: 0x2563eb, dark: 0x2f6fed)
    static let accentSoft = Color(light: 0xe8efff, dark: 0x1c2a45)
    static let accentInk = Color(light: 0x1d4ed8, dark: 0x9cc0ff)
    static let green = Color(light: 0x1a9d55, dark: 0x3ecf8e)
    static let greenSoft = Color(light: 0xe6f6ec, dark: 0x173528)
    static let greenInk = Color(light: 0x0c6b37, dark: 0x7fe3b6)
    static let orange = Color(light: 0xf76b15, dark: 0xff8a3d)
    static let orangeSoft = Color(light: 0xfff0e5, dark: 0x3a2618)
    static let orangeInk = Color(light: 0xa64206, dark: 0xffb585)
    static let redSoft = Color(light: 0xfdecec, dark: 0x3a1f22)
    static let redInk = Color(light: 0xa3262b, dark: 0xffa3a3)
    static let night = Color(hex: 0x0a0e1a)
    static let miss = Color(hex: 0xff9d5c)
}

/// Each exam part has its own colours, and so does each subject that is not for one.
struct Hue {
    let one: Color, two: Color, lit: Color
    /// For text on the card
    let ink: Color
    private static let all: [(UInt32, UInt32, UInt32, UInt32)] = [
        (0xffd6f0, 0xb04dff, 0xfff0fa, 0x7c22c9), (0x8df0ff, 0x4a6bff, 0xd8fbff, 0x2f4fe0),
        (0xd7ffb0, 0x16a37f, 0xf3ffe6, 0x0b7358), (0xcfd4ff, 0x6d5cff, 0xf0f1ff, 0x4f3fe0),
    ]
    private static let parts = [1: 2, 2: 3, 3: 0]
    init(_ name: String) {
        let c = Self.all[examPart(name).flatMap { Self.parts[$0] } ?? name.unicodeScalars.reduce(1) { $0 + Int($1.value) } % Self.all.count]
        one = Color(hex: c.0); two = Color(hex: c.1); lit = Color(hex: c.2); ink = Color(light: c.3, dark: c.0)
    }
}
