import SwiftUI

/// Draws an engraved partitura. The engraver decides positions; this only paints them.
public struct PartituraCanvas: View {
    public var partitura: Partitura
    public var transposeSemitones: Int
    public var width: CGFloat

    public init(partitura: Partitura, transposeSemitones: Int, width: CGFloat) {
        self.partitura = partitura
        self.transposeSemitones = transposeSemitones
        self.width = width
    }

    public var body: some View {
        let space = min(15, max(10, width / 32))
        let engraved = PartituraEngraver.engrave(
            partitura.transposed(by: transposeSemitones),
            width: width,
            staffSpace: space
        )
        Canvas { context, _ in
            for mark in engraved.marks {
                draw(mark, space: space, in: &context)
            }
        }
        .frame(width: max(width, 1), height: max(engraved.size.height, space * 8))
        .accessibilityLabel("Partitura")
    }

    private func draw(_ mark: EngravedMark, space: CGFloat, in context: inout GraphicsContext) {
        switch mark {
        case .staffLine(let rect), .ledger(let rect), .barline(let rect), .stem(let rect):
            context.fill(Path(rect), with: .color(.primary))
        case .beam(let start, let end, let thickness):
            context.fill(beamPath(start: start, end: end, thickness: thickness), with: .color(.primary))
        case .notehead(let center, let filled, let width, _):
            let whole = !filled && width > space * 1.4
            PartituraSymbols.drawNotehead(filled: filled, whole: whole, center: center, space: space, in: &context)
        case .flag(let count, let tip, let stemUp):
            PartituraSymbols.drawFlag(count: count, tip: tip, stemUp: stemUp, space: space, in: &context)
        case .accidental(let alter, let center):
            PartituraSymbols.drawAccidental(alter, center: center, space: space, in: &context)
        case .clef(let clef, let origin, let markSpace):
            PartituraSymbols.drawClef(clef, origin: origin, space: markSpace, in: &context)
        case .fifths(let fifths, let origin, let markSpace, let clef):
            drawSignature(fifths, origin: origin, space: markSpace, clef: clef, in: &context)
        case .time(let time, let origin, let markSpace):
            let column = origin.x + markSpace * 0.42
            drawGlyph("\(time.beats)", size: markSpace * 1.85, at: CGPoint(x: column, y: origin.y - markSpace * 0.42), in: &context)
            drawGlyph("\(time.beatValue)", size: markSpace * 1.85, at: CGPoint(x: column, y: origin.y + markSpace * 0.72), in: &context)
        case .rest(let length, let center, let markSpace):
            PartituraSymbols.drawRest(length, center: center, space: markSpace, in: &context)
        case .dot(let center):
            let radius = max(1.3, space * 0.16)
            context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(.primary))
        case .measureNumber(let number, let origin):
            context.draw(
                Text("\(number)").font(.system(size: space * 1.05, weight: .medium)).foregroundStyle(.secondary),
                at: origin,
                anchor: .bottomLeading
            )
        }
    }

    private func beamPath(start: CGPoint, end: CGPoint, thickness: CGFloat) -> Path {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(hypot(dx, dy), 0.01)
        let nx = -dy / len * thickness
        let ny = dx / len * thickness
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        path.addLine(to: CGPoint(x: end.x + nx, y: end.y + ny))
        path.addLine(to: CGPoint(x: start.x + nx, y: start.y + ny))
        path.closeSubpath()
        return path
    }

    private func drawSignature(
        _ fifths: Int,
        origin: CGPoint,
        space: CGFloat,
        clef: Clef,
        in context: inout GraphicsContext
    ) {
        let count = min(abs(fifths), 7)
        guard count > 0 else { return }
        let alter = fifths > 0 ? 1 : -1
        let steps = fifths > 0 ? sharpSteps(clef) : flatSteps(clef)
        let bottom = origin.y
        for index in 0..<count {
            let relative = steps[index]
            let y = bottom - CGFloat(relative) * space / 2
            let x = origin.x + CGFloat(index) * space * 1.05
            PartituraSymbols.drawAccidental(alter, center: CGPoint(x: x, y: y), space: space, in: &context)
        }
    }

    private func sharpSteps(_ clef: Clef) -> [Int] {
        clef == .treble ? [8, 5, 9, 6, 3, 7, 4] : [6, 3, 7, 4, 1, 5, 2]
    }

    private func flatSteps(_ clef: Clef) -> [Int] {
        clef == .treble ? [4, 7, 3, 6, 2, 5, 1] : [2, 5, 1, 4, 0, 3, -1]
    }

    private func drawGlyph(_ text: String, size: CGFloat, at point: CGPoint, in context: inout GraphicsContext) {
        context.draw(
            Text(text).font(.system(size: size, weight: .bold, design: .serif)).foregroundStyle(.primary),
            at: point,
            anchor: .center
        )
    }
}

public struct PartituraReaderView: View {
    @Bindable var session: PartituraSession
    var transposeSemitones: Int
    var metronomeBPM: Int
    var onUseTempo: (Int) -> Void

    public init(
        session: PartituraSession,
        transposeSemitones: Int,
        metronomeBPM: Int,
        onUseTempo: @escaping (Int) -> Void
    ) {
        self.session = session
        self.transposeSemitones = transposeSemitones
        self.metronomeBPM = metronomeBPM
        self.onUseTempo = onUseTempo
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.leading, 18)
                .padding(.trailing, headerTrailing)
                .padding(.top, 8)
                .padding(.bottom, 8)
            GeometryReader { geo in
                ScrollView {
                    bodyContent(width: max(geo.size.width - 36, 160))
                        .padding(.horizontal, 18)
                        .padding(.top, 4)
                        .padding(.bottom, 48)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var headerTrailing: CGFloat {
        #if os(iOS)
        58
        #else
        16
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if session.versions.count > 1 {
                    Menu {
                        ForEach(session.versions) { version in
                            Button {
                                session.select(versionID: version.id)
                            } label: {
                                if version.id == session.selectedVersionID {
                                    Label(version.name, systemImage: "checkmark")
                                } else {
                                    Text(version.name)
                                }
                            }
                        }
                    } label: {
                        Text(currentName)
                            .font(.subheadline.weight(.semibold))
                    }
                } else if let name = session.versions.first?.name {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: 8)
                Button("Cifra") {
                    session.toggle()
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            if let tempo = session.partitura?.tempo {
                HStack(spacing: 8) {
                    Text("\(tempo) BPM")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if tempo != metronomeBPM {
                        Button("Usar no metrônomo") {
                            onUseTempo(tempo)
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func bodyContent(width: CGFloat) -> some View {
        if session.isLoadingScore && session.partitura == nil {
            ProgressView("Lendo a partitura…")
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 40)
        } else if let message = session.errorMessage, session.partitura == nil {
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .padding(.top, 24)
        } else if let partitura = session.partitura {
            ForEach(partitura.parts) { part in
                VStack(alignment: .leading, spacing: 4) {
                    if partitura.parts.count > 1 {
                        Text(part.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    PartituraCanvas(
                        partitura: Partitura(title: partitura.title, parts: [part], tempo: partitura.tempo),
                        transposeSemitones: transposeSemitones,
                        width: width
                    )
                }
            }
        }
    }

    private var currentName: String {
        session.versions.first { $0.id == session.selectedVersionID }?.name ?? "Partitura"
    }
}
