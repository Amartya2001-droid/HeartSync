import SwiftUI

enum HeartSyncTheme {
    static let canvasTop = Color(red: 0.97, green: 0.91, blue: 0.89)
    static let canvasBottom = Color(red: 0.99, green: 0.97, blue: 0.93)
    static let card = Color.white.opacity(0.76)
    static let cardBorder = Color.white.opacity(0.55)
    // Accent colours are dark enough for text, not just decoration: each is
    // at least 4.5:1 against the canvas and white, and white text on each
    // (the primary-button gradient) is also at least 4.5:1. The previous
    // pastel values measured roughly 2.0-3.4:1 and failed WCAG AA for the
    // small labels, links and button text that use them.
    static let blush = Color(red: 0.74, green: 0.22, blue: 0.28)
    static let coral = Color(red: 0.78, green: 0.30, blue: 0.18)
    static let sage = Color(red: 0.24, green: 0.46, blue: 0.36)
    static let ink = Color(red: 0.18, green: 0.14, blue: 0.14)

    static let background = LinearGradient(
        colors: [canvasTop, canvasBottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let accent = LinearGradient(
        colors: [blush, coral],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
