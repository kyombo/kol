import SwiftUI

/// Same colours as Vyrel Movie Store on the PC.
enum Theme {
    static let bg = Color(red: 7.0 / 255.0, green: 7.0 / 255.0, blue: 8.0 / 255.0)
    static let bar = Color(red: 16.0 / 255.0, green: 16.0 / 255.0, blue: 20.0 / 255.0)
    static let card = Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 34.0 / 255.0)
    static let line = Color(red: 50.0 / 255.0, green: 50.0 / 255.0, blue: 58.0 / 255.0)
    static let muted = Color(red: 150.0 / 255.0, green: 152.0 / 255.0, blue: 162.0 / 255.0)
    static let accent = Color(red: 240.0 / 255.0, green: 33.0 / 255.0, blue: 91.0 / 255.0)
    static let gold = Color(red: 255.0 / 255.0, green: 193.0 / 255.0, blue: 7.0 / 255.0)

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }

    private static func hash(_ text: String) -> Int {
        var h = 0
        for u in text.unicodeScalars {
            h = (h * 31 + Int(u.value)) % 100003
        }
        return h
    }

    /// Same VJ = same badge colour everywhere (matches the PC program).
    static func vjColor(_ name: String) -> Color {
        let n = name.lowercased()
        if n.contains("ice") { return rgb(0, 105, 170) }
        if n.contains("soul") { return rgb(130, 60, 150) }
        if n.contains("junior") { return rgb(205, 35, 60) }
        if n.contains("emmy") { return rgb(194, 24, 91) }
        if n.contains("jingo") { return rgb(21, 128, 61) }
        if n.contains("mark") { return rgb(146, 72, 18) }
        if n.contains("ivo") { return rgb(22, 185, 60) }
        let palette: [Color] = [rgb(0, 128, 96), rgb(200, 120, 0), rgb(60, 90, 200), rgb(160, 50, 110)]
        return palette[hash(n) % palette.count]
    }

    /// Colour of the cover that is drawn for a movie with no picture.
    static func coverColor(_ title: String) -> Color {
        let palette: [Color] = [rgb(120, 30, 60), rgb(30, 70, 120), rgb(20, 100, 80), rgb(110, 70, 20), rgb(80, 40, 120)]
        return palette[hash(title.lowercased()) % palette.count]
    }
}
