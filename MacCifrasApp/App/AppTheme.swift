import SwiftUI

/// Near-black canvas + soft leaf green (#4ADE80) — high-contrast Liquid Glass friendly.
enum AppTheme {
    /// CTAs, selection, active chrome.
    static let accent = Color(red: 0.29, green: 0.87, blue: 0.50)

    /// Chord names and fret/key highlights (same family, slightly softer on dense text).
    static let chord = Color(red: 0.42, green: 0.92, blue: 0.62)

    /// App / reader base.
    static let canvas = Color(red: 0.02, green: 0.02, blue: 0.02)

    /// Lifted surface (cards, panels).
    static let mist = Color(red: 0.09, green: 0.09, blue: 0.09)

    /// Leaf-tinted bloom for atmosphere (kept dark so it doesn't wash the UI).
    static let bloom = Color(red: 0.10, green: 0.20, blue: 0.13)

    /// Cool edge light / borders.
    static let haze = Color(red: 0.16, green: 0.16, blue: 0.16)
}
