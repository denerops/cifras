import Foundation

extension CifraToken: Codable {
    private enum CodingKeys: String, CodingKey {
        case type, value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "text":
            self.init(kind: .text(try container.decode(String.self, forKey: .value)))
        case "chord":
            self.init(kind: .chord(try container.decode(String.self, forKey: .value)))
        case "lineBreak":
            self.init(kind: .lineBreak)
        case "tablatureText":
            self.init(kind: .tablatureText(try container.decode(String.self, forKey: .value)))
        case "tablatureChord":
            self.init(kind: .tablatureChord(try container.decode(String.self, forKey: .value)))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unknown token type \(type)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch kind {
        case .text(let value):
            try container.encode("text", forKey: .type)
            try container.encode(value, forKey: .value)
        case .chord(let value):
            try container.encode("chord", forKey: .type)
            try container.encode(value, forKey: .value)
        case .lineBreak:
            try container.encode("lineBreak", forKey: .type)
        case .tablatureText(let value):
            try container.encode("tablatureText", forKey: .type)
            try container.encode(value, forKey: .value)
        case .tablatureChord(let value):
            try container.encode("tablatureChord", forKey: .type)
            try container.encode(value, forKey: .value)
        }
    }
}

extension ChordShape: Codable {
    enum CodingKeys: String, CodingKey {
        case instrumentType, tuning, frets
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            instrumentType: try container.decode(Int.self, forKey: .instrumentType),
            tuning: try container.decode(String.self, forKey: .tuning),
            frets: try container.decode([String].self, forKey: .frets)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(instrumentType, forKey: .instrumentType)
        try container.encode(tuning, forKey: .tuning)
        try container.encode(frets, forKey: .frets)
    }
}

extension Chord: Codable {
    enum CodingKeys: String, CodingKey {
        case displayName, shapeName, shapes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            displayName: try container.decode(String.self, forKey: .displayName),
            shapeName: try container.decode(String.self, forKey: .shapeName),
            shapes: try container.decode([ChordShape].self, forKey: .shapes)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(shapeName, forKey: .shapeName)
        try container.encode(shapes, forKey: .shapes)
    }
}

extension SongDocument: Codable {
    enum CodingKeys: String, CodingKey {
        case id, title, artist, key, capo, tuning, sourceURL, tokens, chords
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(String.self, forKey: .id),
            title: try container.decode(String.self, forKey: .title),
            artist: try container.decode(String.self, forKey: .artist),
            key: try container.decode(String.self, forKey: .key),
            capo: try container.decode(Int.self, forKey: .capo),
            tuning: try container.decode(String.self, forKey: .tuning),
            sourceURL: try container.decode(URL.self, forKey: .sourceURL),
            tokens: try container.decode([CifraToken].self, forKey: .tokens),
            chords: try container.decode([Chord].self, forKey: .chords)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(artist, forKey: .artist)
        try container.encode(key, forKey: .key)
        try container.encode(capo, forKey: .capo)
        try container.encode(tuning, forKey: .tuning)
        try container.encode(sourceURL, forKey: .sourceURL)
        try container.encode(tokens, forKey: .tokens)
        try container.encode(chords, forKey: .chords)
    }
}
