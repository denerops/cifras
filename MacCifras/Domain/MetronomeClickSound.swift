import Foundation

/// In-memory WAV ticks so Mac and iOS share accent vs regular clicks without bundled assets.
public enum MetronomeClickSound: Sendable {
    public static func wav(accent: Bool) -> Data? {
        let sampleRate = 44_100
        let duration = accent ? 0.055 : 0.038
        let frequency = accent ? 1_760.0 : 980.0
        let decay = accent ? 42.0 : 62.0
        let amplitude = accent ? 0.84 : 0.52
        let sampleCount = Int(Double(sampleRate) * duration)
        guard sampleCount > 0 else { return nil }

        var samples = [Int16](repeating: 0, count: sampleCount)
        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleRate)
            let envelope = exp(-t * decay)
            let value = sin(2 * Double.pi * frequency * t) * envelope
            samples[i] = Int16(max(-1, min(1, value)) * Double(Int16.max) * amplitude)
        }

        let dataSize = sampleCount * MemoryLayout<Int16>.size
        var data = Data()
        data.reserveCapacity(44 + dataSize)

        func appendASCII(_ string: String) {
            data.append(contentsOf: string.utf8)
        }
        func appendUInt16(_ value: UInt16) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        func appendUInt32(_ value: UInt32) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendUInt32(UInt32(36 + dataSize))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32(16)
        appendUInt16(1)
        appendUInt16(1)
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(sampleRate * MemoryLayout<Int16>.size))
        appendUInt16(UInt16(MemoryLayout<Int16>.size))
        appendUInt16(16)
        appendASCII("data")
        appendUInt32(UInt32(dataSize))
        for sample in samples {
            var little = sample.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        return data
    }
}
