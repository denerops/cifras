import Foundation

/// Bundled Cifra Club per-note MP3s (`{bank}-{midi}.mp3`).
enum ChordSampleBundle {
    static func data(bank: Int, midi: Int) -> Data? {
        guard let url = url(bank: bank, midi: midi) else { return nil }
        return try? Data(contentsOf: url)
    }

    static func url(bank: Int, midi: Int) -> URL? {
        let name = "\(bank)-\(midi)"
        for bundle in bundles {
            if let url = bundle.url(forResource: name, withExtension: "mp3", subdirectory: "ChordSamples") {
                return url
            }
            if let url = bundle.url(forResource: name, withExtension: "mp3") {
                return url
            }
        }
        return nil
    }

    private static var bundles: [Bundle] {
        var list: [Bundle] = []
        #if SWIFT_PACKAGE
        list.append(.module)
        #endif
        list.append(Bundle(for: ChordSoundPlayer.self))
        list.append(.main)
        return list
    }
}
