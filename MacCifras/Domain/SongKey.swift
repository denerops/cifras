import Foundation

public enum SongKey {
    /// Cifra Club uses `?` when the original key is unknown; treat as absent.
    public static func normalized(_ raw: String) -> String {
        raw == "?" ? "" : raw
    }
}
