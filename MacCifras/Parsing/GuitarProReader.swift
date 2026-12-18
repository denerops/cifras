import Foundation

public enum GuitarProError: LocalizedError, Equatable, Sendable {
    case truncated(String)
    case unsupported(String)

    public var errorDescription: String? {
        switch self {
        case .truncated:
            return "O arquivo da partitura veio incompleto."
        case .unsupported(let message):
            return message
        }
    }
}

/// Reads Guitar Pro 3, 4 and 5 into a partitura. Guitar Pro 6 and 7 stay out.
public enum GuitarProReader {
    public static func partitura(from data: Data) throws -> Partitura {
        if data.starts(with: Data("BCFZ".utf8)) || data.starts(with: Data("PK".utf8)) {
            throw GuitarProError.unsupported(
                "Essa versão é Guitar Pro 6 ou 7. Escolhe outra partitura da música."
            )
        }
        var cursor = Cursor(data: data)
        let version = try cursor.byteSizeString(30)
        let format: Format
        switch version {
        case "FICHIER GUITAR PRO v3.00":
            format = .v3
        case "FICHIER GUITAR PRO v4.00", "FICHIER GUITAR PRO v4.06", "FICHIER GUITAR PRO L4.06":
            format = .v4
        case "FICHIER GUITAR PRO v5.00":
            format = .v5
        case "FICHIER GUITAR PRO v5.10":
            format = .v51
        default:
            throw GuitarProError.unsupported("Não sei ler esta versão de partitura (\(version)).")
        }
        return try SongReader(cursor: cursor, format: format).read()
    }

    private enum Format {
        case v3, v4, v5, v51

        var isGP5: Bool {
            self == .v5 || self == .v51
        }

        var isAtLeast4: Bool {
            self != .v3
        }
    }

    private struct SongReader {
        var cursor: Cursor
        var format: Format

        func read() throws -> Partitura {
            var reader = self
            if format.isGP5 {
                return try reader.readGP5()
            }
            return try reader.readGP3or4()
        }

        private mutating func readGP5() throws -> Partitura {
            cursor.stage = "info"
            let info = try readScoreInfo(includesMusic: true)
            cursor.stage = "lyrics"
            _ = try readLyrics()
            if format == .v51 {
                _ = try cursor.i32()
                _ = try cursor.i32()
                try cursor.skip(11)
            }
            cursor.stage = "page"
            try readPageSetup()
            _ = try cursor.intByteSizeString()
            let tempo = try cursor.i32()
            if format == .v51 {
                _ = try cursor.u8()
            }
            let songFifths = try cursor.i8()
            _ = try cursor.i32()
            cursor.stage = "channels"
            let channels = try readChannels()
            try cursor.skip(19 * 2)
            _ = try cursor.i32()
            let measureCount = try cursor.i32()
            let trackCount = try cursor.i32()
            guard (1...5_000).contains(measureCount), (1...64).contains(trackCount) else {
                throw GuitarProError.truncated("counts \(measureCount)x\(trackCount) @\(cursor.offset)")
            }
            cursor.stage = "headers"
            let headers = try readMeasureHeaders(count: measureCount, songFifths: songFifths, gp5: true)
            cursor.stage = "tracks"
            let tracks = try readTracks(count: trackCount, channels: channels, gp5: true)
            cursor.stage = "measures"
            let filled = try readBodies(tracks: tracks, headers: headers, voices: 2)
            return try makePartitura(title: info, tempo: tempo, tracks: filled)
        }

        private mutating func readGP3or4() throws -> Partitura {
            let info = try readScoreInfo(includesMusic: false)
            _ = try cursor.u8()
            if format == .v4 {
                _ = try readLyrics()
            }
            let tempo = try cursor.i32()
            let songFifths = try cursor.i32()
            if format == .v4 {
                _ = try cursor.i8()
            }
            let channels = try readChannels()
            let measureCount = try cursor.i32()
            let trackCount = try cursor.i32()
            guard (1...5_000).contains(measureCount), (1...64).contains(trackCount) else {
                throw GuitarProError.truncated("counts \(measureCount)x\(trackCount) @\(cursor.offset)")
            }
            let headers = try readMeasureHeaders(count: measureCount, songFifths: songFifths, gp5: false)
            let tracks = try readTracks(count: trackCount, channels: channels, gp5: false)
            let filled = try readBodies(tracks: tracks, headers: headers, voices: 1)
            return try makePartitura(title: info, tempo: tempo, tracks: filled)
        }

        private mutating func readScoreInfo(includesMusic: Bool) throws -> String {
            let title = try cursor.intByteSizeString()
            _ = try cursor.intByteSizeString()
            let artist = try cursor.intByteSizeString()
            _ = try cursor.intByteSizeString()
            _ = try cursor.intByteSizeString()
            if includesMusic {
                _ = try cursor.intByteSizeString()
            }
            _ = try cursor.intByteSizeString()
            _ = try cursor.intByteSizeString()
            _ = try cursor.intByteSizeString()
            let notes = try cursor.i32()
            guard (0...200).contains(notes) else {
                throw GuitarProError.truncated("notice \(notes) @\(cursor.offset)")
            }
            for _ in 0..<notes {
                _ = try cursor.intByteSizeString()
            }
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { return name }
            return artist.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        private mutating func readLyrics() throws -> Void {
            _ = try cursor.i32()
            for _ in 0..<5 {
                _ = try cursor.i32()
                _ = try cursor.intSizeString()
            }
        }

        private mutating func readPageSetup() throws {
            try cursor.skip(4 * 7)
            _ = try cursor.i16()
            for _ in 0..<10 {
                _ = try cursor.intByteSizeString()
            }
        }

        private mutating func readChannels() throws -> [Int] {
            var instruments: [Int] = []
            for _ in 0..<64 {
                let instrument = try cursor.i32()
                try cursor.skip(6 + 2)
                instruments.append(instrument)
            }
            return instruments
        }

        private struct Header {
            var fifths: Int
            var beats: Int
            var beatValue: Int
            var declaresKey: Bool
            var declaresTime: Bool
        }

        private mutating func readMeasureHeaders(count: Int, songFifths: Int, gp5: Bool) throws -> [Header] {
            var fifths = songFifths
            var beats = 4
            var beatValue = 4
            var headers: [Header] = []
            for index in 0..<count {
                if gp5, index > 0 {
                    try cursor.skip(1)
                }
                let flags = try cursor.u8()
                var declaresTime = false
                if flags & 0x01 != 0 {
                    beats = try cursor.i8()
                    declaresTime = true
                }
                if flags & 0x02 != 0 {
                    beatValue = Self.beatValue(try cursor.i8())
                    declaresTime = true
                }
                if flags & 0x08 != 0 {
                    _ = try cursor.i8()
                }
                if !gp5, flags & 0x10 != 0 {
                    _ = try cursor.u8()
                }
                if flags & 0x20 != 0 {
                    _ = try cursor.intByteSizeString()
                    try cursor.skip(4)
                }
                var declaresKey = false
                if flags & 0x40 != 0 {
                    fifths = try cursor.i8()
                    _ = try cursor.i8()
                    declaresKey = true
                }
                if gp5, flags & 0x10 != 0 {
                    _ = try cursor.u8()
                }
                if gp5 {
                    if flags & 0x03 != 0 {
                        try cursor.skip(4)
                    }
                    if flags & 0x10 == 0 {
                        try cursor.skip(1)
                    }
                    _ = try cursor.u8()
                }
                headers.append(Header(
                    fifths: fifths,
                    beats: max(1, beats),
                    beatValue: beatValue,
                    declaresKey: declaresKey || index == 0,
                    declaresTime: declaresTime || index == 0
                ))
            }
            return headers
        }

        struct TrackDraft {
            var name: String
            var instrument: Int
            var capo: Int
            var tuning: [Int]
            var percussion: Bool
            var clef: Int
            var clefSecondary: Int
            var measures: [GPMeasure]
        }

        private mutating func readTracks(count: Int, channels: [Int], gp5: Bool) throws -> [TrackDraft] {
            var tracks: [TrackDraft] = []
            for index in 0..<count {
                if gp5, index == 0 || format == .v5 {
                    try cursor.skip(1)
                }
                let flags = try cursor.u8()
                var percussion = flags & 0x01 != 0
                let name = try cursor.byteSizeString(40).trimmingCharacters(in: .whitespacesAndNewlines)
                let stringCount = try cursor.i32()
                var tuning: [Int] = []
                for stringIndex in 0..<7 {
                    let midi = try cursor.i32()
                    if stringIndex < stringCount {
                        tuning.append(midi)
                    }
                }
                _ = try cursor.i32()
                let channelIndex = try cursor.i32() - 1
                _ = try cursor.i32()
                let instrument = channels.indices.contains(channelIndex) ? channels[channelIndex] : 0
                if channelIndex == 9 { percussion = true }
                _ = try cursor.i32()
                let capo = max(0, try cursor.i32())
                try cursor.skip(4)
                var clef = 0
                var clefSecondary = 0
                if gp5 {
                    _ = try cursor.i16()
                    try cursor.skip(3)
                    clef = try cursor.i32()
                    clefSecondary = try cursor.i32()
                    _ = try cursor.i32()
                    try cursor.skip(12)
                    _ = try cursor.i32()
                    _ = try cursor.i32()
                    _ = try cursor.i32()
                    if format == .v5 {
                        _ = try cursor.i16()
                        try cursor.skip(1)
                    } else {
                        _ = try cursor.i32()
                        try cursor.skip(4)
                        _ = try cursor.intByteSizeString()
                        _ = try cursor.intByteSizeString()
                    }
                }
                tracks.append(TrackDraft(
                    name: name.isEmpty ? "Pista \(index + 1)" : name,
                    instrument: instrument,
                    capo: capo,
                    tuning: tuning,
                    percussion: percussion,
                    clef: clef,
                    clefSecondary: clefSecondary,
                    measures: []
                ))
            }
            if gp5 {
                try cursor.skip(format == .v5 ? 2 : 1)
            }
            return tracks
        }

        private mutating func readBodies(tracks: [TrackDraft], headers: [Header], voices: Int) throws -> [TrackDraft] {
            var tracks = tracks
            for (measureIndex, header) in headers.enumerated() {
                for index in tracks.indices {
                    cursor.stage = "m\(measureIndex) t\(index)"
                    let measure = try readMeasure(track: tracks[index], header: header, voices: voices)
                    tracks[index].measures.append(measure)
                }
            }
            return tracks
        }

        private mutating func readMeasure(track: TrackDraft, header: Header, voices: Int) throws -> GPMeasure {
            var voiceEvents: [[GPEvent]] = []
            var lastFrets = Array(repeating: 0, count: max(track.tuning.count, 1))
            for _ in 0..<voices {
                let beatCount = try cursor.i32()
                guard (0...5_000).contains(beatCount) else {
                    throw GuitarProError.truncated("beats \(beatCount) @\(cursor.offset)")
                }
                var events: [GPEvent] = []
                for _ in 0..<beatCount {
                    if let event = try readBeat(track: track, lastFrets: &lastFrets) {
                        events.append(event)
                    }
                }
                voiceEvents.append(events)
            }
            if voices == 2, cursor.offset < cursor.data.count {
                _ = try cursor.u8()
            }
            let chosen = voiceEvents.max { pitched($0) < pitched($1) } ?? []
            return GPMeasure(
                fifths: header.fifths,
                beats: header.beats,
                beatValue: header.beatValue,
                declaresKey: header.declaresKey,
                declaresTime: header.declaresTime,
                events: chosen
            )
        }

        private func pitched(_ events: [GPEvent]) -> Int {
            events.reduce(0) { $0 + ($1.pitches.isEmpty ? 0 : $1.pitches.count) }
        }

        private mutating func readBeat(track: TrackDraft, lastFrets: inout [Int]) throws -> GPEvent? {
            let flags = try cursor.u8()
            var status = 1
            if flags & 0x40 != 0 {
                status = try cursor.u8()
            }
            let length = try readLength(flags: flags)
            if flags & 0x02 != 0 {
                try skipChord()
            }
            if flags & 0x04 != 0 {
                _ = try cursor.intByteSizeString()
            }
            if flags & 0x08 != 0 {
                try skipBeatEffects()
            }
            if flags & 0x10 != 0 {
                try skipMixTable()
            }
            let stringFlags = try cursor.u8()
            var pitches: [Int] = []
            for (offset, open) in track.tuning.enumerated() {
                let stringNumber = offset + 1
                guard stringFlags & (1 << (7 - stringNumber)) != 0 else { continue }
                let fret = try readNoteFret(stringIndex: offset, lastFrets: &lastFrets)
                pitches.append(open + track.capo + fret)
            }
            if format.isGP5 {
                let flags2 = try cursor.i16()
                if flags2 & 0x0800 != 0 {
                    _ = try cursor.u8()
                }
            }
            if status == 0 { return nil }
            if pitches.isEmpty {
                return GPEvent(pitches: [], length: length)
            }
            return GPEvent(pitches: pitches, length: length)
        }

        private mutating func readLength(flags: Int) throws -> NoteLength {
            let value = try cursor.i8()
            var enters = 1
            var times = 1
            if flags & 0x20 != 0 {
                let tuplet = try cursor.i32()
                switch tuplet {
                case 3: (enters, times) = (3, 2)
                case 5: (enters, times) = (5, 4)
                case 6: (enters, times) = (6, 4)
                case 7: (enters, times) = (7, 4)
                case 9: (enters, times) = (9, 8)
                case 10: (enters, times) = (10, 8)
                case 11: (enters, times) = (11, 8)
                case 12: (enters, times) = (12, 8)
                case 13: (enters, times) = (13, 8)
                default: break
                }
            }
            return Self.noteLength(valueByte: value, dotted: flags & 0x01 != 0, enters: enters, times: times)
        }

        private mutating func readNoteFret(stringIndex: Int, lastFrets: inout [Int]) throws -> Int {
            let flags = try cursor.u8()
            var type = 1
            if format.isGP5 {
                if flags & 0x20 != 0 {
                    type = try cursor.u8()
                }
                if flags & 0x10 != 0 { _ = try cursor.i8() }
                var fret = lastFrets.indices.contains(stringIndex) ? lastFrets[stringIndex] : 0
                if flags & 0x20 != 0 {
                    let written = try cursor.i8()
                    if type != 2 { fret = written }
                }
                if flags & 0x80 != 0 { try cursor.skip(2) }
                if flags & 0x01 != 0 { try cursor.skip(8) }
                _ = try cursor.u8()
                if flags & 0x08 != 0 { try skipNoteEffects() }
                if stringIndex < lastFrets.count { lastFrets[stringIndex] = fret }
                return min(max(fret, 0), 99)
            }

            if flags & 0x20 != 0 { type = try cursor.u8() }
            if flags & 0x01 != 0 { try cursor.skip(2) }
            if flags & 0x10 != 0 { _ = try cursor.i8() }
            var fret = lastFrets.indices.contains(stringIndex) ? lastFrets[stringIndex] : 0
            if flags & 0x20 != 0 {
                let written = try cursor.i8()
                if type != 2 { fret = written }
            }
            if flags & 0x80 != 0 { try cursor.skip(2) }
            if flags & 0x08 != 0 { try skipNoteEffects() }
            if stringIndex < lastFrets.count { lastFrets[stringIndex] = fret }
            return min(max(fret, 0), 99)
        }

        private mutating func skipChord() throws {
            let modern = try cursor.u8() != 0
            if !modern {
                _ = try cursor.intByteSizeString()
                let first = try cursor.i32()
                if first != 0 { try cursor.skip(6 * 4) }
                return
            }
            if format == .v3 {
                _ = try cursor.u8()
                try cursor.skip(3)
                try cursor.skip(4 * 5)
                _ = try cursor.u8()
                _ = try cursor.byteSizeString(22)
                try cursor.skip(4 * 3)
                try cursor.skip(4)
                try cursor.skip(6 * 4)
                _ = try cursor.i32()
                try cursor.skip(2 * 4 * 3)
                try cursor.skip(7)
                try cursor.skip(1)
                return
            }
            _ = try cursor.u8()
            try cursor.skip(3)
            try cursor.skip(3)
            try cursor.skip(4 * 2)
            _ = try cursor.u8()
            _ = try cursor.byteSizeString(22)
            try cursor.skip(3)
            try cursor.skip(4)
            try cursor.skip(7 * 4)
            _ = try cursor.u8()
            try cursor.skip(5 * 3)
            try cursor.skip(7)
            try cursor.skip(1)
            try cursor.skip(7)
            _ = try cursor.u8()
        }

        private mutating func skipBeatEffects() throws {
            if format == .v3 {
                let flags = try cursor.u8()
                if flags & 0x20 != 0 {
                    let kind = try cursor.u8()
                    if kind == 0 {
                        _ = try cursor.i32()
                    } else {
                        _ = try cursor.i32()
                    }
                }
                if flags & 0x40 != 0 { try cursor.skip(2) }
                return
            }
            let flags1 = try cursor.u8()
            let flags2 = try cursor.u8()
            if flags1 & 0x20 != 0 { _ = try cursor.i8() }
            if flags2 & 0x04 != 0 { try skipBend() }
            if flags1 & 0x40 != 0 { try cursor.skip(2) }
            if flags2 & 0x02 != 0 { _ = try cursor.i8() }
        }

        private mutating func skipMixTable() throws {
            if format.isGP5 {
                _ = try cursor.i8()
                try skipRSEInstrument()
                if format == .v5 { try cursor.skip(1) }
                var present: [Bool] = []
                for _ in 0..<6 {
                    present.append(try cursor.i8() >= 0)
                }
                _ = try cursor.intByteSizeString()
                let tempoChanged = try cursor.i32() >= 0
                for flag in present where flag {
                    _ = try cursor.i8()
                }
                if tempoChanged {
                    _ = try cursor.i8()
                    if format == .v51 { _ = try cursor.u8() }
                }
                let flags = try cursor.u8()
                _ = flags
                _ = try cursor.i8()
                if format == .v51 {
                    _ = try cursor.intByteSizeString()
                    _ = try cursor.intByteSizeString()
                }
                return
            }

            var present: [Bool] = []
            for _ in 0..<7 {
                present.append(try cursor.i8() >= 0)
            }
            let tempoChanged = try cursor.i32() >= 0
            // The first value is the instrument. It has no duration byte.
            for flag in present.dropFirst() where flag {
                _ = try cursor.i8()
            }
            if tempoChanged { _ = try cursor.i8() }
            if format == .v4 { _ = try cursor.u8() }
        }

        private mutating func skipRSEInstrument() throws {
            try cursor.skip(4 * 3)
            if format == .v5 {
                try cursor.skip(2)
                try cursor.skip(1)
            } else {
                try cursor.skip(4)
            }
        }

        private mutating func skipNoteEffects() throws {
            if format == .v3 {
                let flags = try cursor.u8()
                if flags & 0x01 != 0 { try skipBend() }
                if flags & 0x10 != 0 { try cursor.skip(4) }
                return
            }
            let flags1 = try cursor.u8()
            let flags2 = try cursor.u8()
            if flags1 & 0x01 != 0 { try skipBend() }
            if flags1 & 0x10 != 0 {
                try cursor.skip(format.isGP5 ? 5 : 4)
            }
            if flags2 & 0x04 != 0 { _ = try cursor.i8() }
            if flags2 & 0x08 != 0 { _ = try cursor.u8() }
            if flags2 & 0x10 != 0 { try skipHarmonic() }
            if flags2 & 0x20 != 0 { try cursor.skip(2) }
        }

        private mutating func skipHarmonic() throws {
            if !format.isGP5 {
                _ = try cursor.i8()
                return
            }
            let kind = try cursor.i8()
            if kind == 2 { try cursor.skip(3) }
            if kind == 3 { _ = try cursor.u8() }
        }

        private mutating func skipBend() throws {
            _ = try cursor.i8()
            _ = try cursor.i32()
            let points = try cursor.i32()
            guard (0...64).contains(points) else {
                throw GuitarProError.truncated("bend \(points) @\(cursor.offset)")
            }
            for _ in 0..<points {
                try cursor.skip(4 + 4 + 1)
            }
        }

        private static func beatValue(_ raw: Int) -> Int {
            if [1, 2, 4, 8, 16, 32].contains(raw) { return raw }
            let shifted = 1 << (raw + 2)
            if (0...6).contains(raw + 2), [1, 2, 4, 8, 16, 32].contains(shifted) { return shifted }
            return 4
        }

        private static func noteLength(valueByte: Int, dotted: Bool, enters: Int, times: Int) -> NoteLength {
            let steps = valueByte + 2
            var quarters = 4
            var divisor = steps >= 0 && steps <= 8 ? (1 << steps) : 4
            if dotted {
                quarters *= 3
                divisor *= 2
            }
            if enters > 1 {
                quarters *= max(times, 1)
                divisor *= enters
            }
            let divisorSafe = max(divisor, 1)
            let factor = gcd(abs(quarters), divisorSafe)
            return NoteLength(quarters: quarters / factor, divisor: divisorSafe / factor)
        }

        private static func gcd(_ a: Int, _ b: Int) -> Int {
            var a = a
            var b = b
            while b != 0 {
                (a, b) = (b, a % b)
            }
            return max(a, 1)
        }
    }

    private struct GPMeasure {
        var fifths: Int
        var beats: Int
        var beatValue: Int
        var declaresKey: Bool
        var declaresTime: Bool
        var events: [GPEvent]
    }

    private struct GPEvent {
        var pitches: [Int]
        var length: NoteLength
    }

    private static func makePartitura(title: String, tempo: Int, tracks: [SongReader.TrackDraft]) throws -> Partitura {
        let parts = tracks.enumerated().compactMap { index, track -> PartituraPart? in
            guard !track.percussion, !track.tuning.isEmpty else { return nil }
            let writtenOctave = writesGuitarOctave(track)
            let grand = track.clefSecondary >= 10 && track.clef < 10
            if grand {
                let treble = staff(track, clef: .treble, writtenOctave: 0) { $0 >= 60 }
                let bass = staff(track, clef: .bass, writtenOctave: 0) { $0 < 60 }
                return PartituraPart(id: "\(index)", name: track.name, staves: [treble, bass])
            }
            let bassInstrument = (32...39).contains(track.instrument)
            let clef: Clef = track.clef >= 10 || (track.clef == 0 && bassInstrument) ? .bass : .treble
            return PartituraPart(
                id: "\(index)",
                name: track.name,
                staves: [staff(track, clef: clef, writtenOctave: writtenOctave) { _ in true }]
            )
        }
        guard !parts.isEmpty else {
            throw GuitarProError.unsupported("Essa partitura só tem bateria.")
        }
        let shown = (20...320).contains(tempo) ? tempo : nil
        return Partitura(title: title, parts: parts, tempo: shown)
    }

    private static func writesGuitarOctave(_ track: SongReader.TrackDraft) -> Int {
        let guitar = (24...31).contains(track.instrument)
        let high = track.tuning.max() ?? 0
        if guitar || (track.clef < 10 && high >= 60 && track.tuning.count >= 4 && !(32...39).contains(track.instrument)) {
            return 12
        }
        return 0
    }

    private static func staff(
        _ track: SongReader.TrackDraft,
        clef: Clef,
        writtenOctave: Int,
        include: (Int) -> Bool
    ) -> PartituraStaff {
        var runningFifths = 0
        var runningTime = TimeSignature.common
        let measures = track.measures.map { measure -> PartituraMeasure in
            let fifths = max(-7, min(7, measure.fifths))
            let time = TimeSignature(beats: measure.beats, beatValue: measure.beatValue)
            let declaresKey = measure.declaresKey || fifths != runningFifths
            let declaresTime = measure.declaresTime || time != runningTime
            runningFifths = fifths
            runningTime = time
            let events = measure.events.map { event -> PartituraEvent in
                let pitches = event.pitches.filter(include).map {
                    SpelledPitch.spelled($0 + writtenOctave, fifths: fifths)
                }
                if pitches.isEmpty, !event.pitches.isEmpty, !include(event.pitches[0]) {
                    return .rest(event.length)
                }
                if event.pitches.isEmpty || pitches.isEmpty {
                    return .rest(event.length)
                }
                return PartituraEvent(pitches: pitches, length: event.length)
            }
            let filled = events.isEmpty ? [PartituraEvent.rest(barRest(time))] : events
            return PartituraMeasure(
                fifths: declaresKey ? fifths : nil,
                time: declaresTime ? time : nil,
                events: filled
            )
        }
        return PartituraStaff(clef: clef, measures: measures)
    }

    private static func barRest(_ time: TimeSignature) -> NoteLength {
        let quarters = time.beats * 4
        let divisor = max(time.beatValue, 1)
        let factor = songGCD(quarters, divisor)
        return NoteLength(quarters: quarters / factor, divisor: divisor / factor)
    }

    private static func songGCD(_ a: Int, _ b: Int) -> Int {
        var a = abs(a)
        var b = abs(b)
        while b != 0 { (a, b) = (b, a % b) }
        return max(a, 1)
    }
}

    private struct Cursor {
    var data: Data
    var offset = 0
    var stage = ""

    mutating func read(_ count: Int) throws -> Data {
        guard count >= 0, offset + count <= data.count else {
            throw GuitarProError.truncated("\(stage) @\(offset)/\(data.count) +\(count)")
        }
        let slice = data.subdata(in: offset..<(offset + count))
        offset += count
        return slice
    }

    mutating func skip(_ count: Int) throws {
        _ = try read(count)
    }

    mutating func u8() throws -> Int {
        Int(try read(1)[0])
    }

    mutating func i8() throws -> Int {
        Int(Int8(bitPattern: try read(1)[0]))
    }

    mutating func i16() throws -> Int {
        let bytes = [UInt8](try read(2))
        let value = UInt16(bytes[0]) | UInt16(bytes[1]) << 8
        return Int(Int16(bitPattern: value))
    }

    mutating func i32() throws -> Int {
        let bytes = [UInt8](try read(4))
        let value = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
        return Int(Int32(bitPattern: value))
    }

    mutating func byteSizeString(_ count: Int) throws -> String {
        let size = try u8()
        let raw = try read(count)
        let used = raw.prefix(max(0, min(size, count)))
        return String(data: used, encoding: .isoLatin1) ?? ""
    }

    mutating func intByteSizeString() throws -> String {
        let count = try i32()
        guard count > 0 else { return "" }
        return try byteSizeString(count - 1)
    }

    mutating func intSizeString() throws -> String {
        let count = try i32()
        guard count > 0 else { return "" }
        guard count < 1_000_000 else { throw GuitarProError.truncated("string \(count) @\(offset)") }
        let raw = try read(count)
        return String(data: raw, encoding: .isoLatin1) ?? ""
    }
}
