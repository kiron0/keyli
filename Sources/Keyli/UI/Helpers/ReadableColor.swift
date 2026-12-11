import Foundation

enum ReadableColor {
    static func contrast(_ foreground: String, on background: String) -> Double {
        let first = KeyboardTheme.relativeLuminance(hex: foreground)
        let second = KeyboardTheme.relativeLuminance(hex: background)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    static func resolve(_ preferred: String, on background: String) -> String {
        if contrast(preferred, on: background) >= 4.5 { return preferred }
        return contrast("#000000", on: background) >= contrast("#FFFFFF", on: background)
            ? "#000000" : "#FFFFFF"
    }
}
