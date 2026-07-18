import SwiftUI

/// Near-black canvas + neon lime — high-contrast Liquid Glass friendly.
enum AppTheme {
    /// CTAs, selection, active chrome.
    static let accent = Color(red: 0.78, green: 1.0, blue: 0.0)

    /// Chord names and fret/key highlights (same family, slightly softer on dense text).
    static let chord = Color(red: 0.82, green: 1.0, blue: 0.18)

    /// App / reader base.
    static let canvas = Color(red: 0.02, green: 0.02, blue: 0.02)

    /// Lifted surface (cards, panels).
    static let mist = Color(red: 0.09, green: 0.09, blue: 0.09)

    /// Lime-tinted bloom for atmosphere (kept dark so it doesn't wash the UI).
    static let bloom = Color(red: 0.14, green: 0.18, blue: 0.04)

    /// Cool edge light / borders.
    static let haze = Color(red: 0.16, green: 0.16, blue: 0.16)
}
