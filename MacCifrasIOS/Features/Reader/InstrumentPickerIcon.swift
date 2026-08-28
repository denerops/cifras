import SwiftUI
import MacCifrasCore

struct InstrumentPickerIcon: View {
    let kind: InstrumentKind

    var body: some View {
        Group {
            switch kind {
            case .guitar:
                Image(systemName: "guitars")
                    .resizable()
                    .scaledToFit()
            case .keyboard:
                Image(systemName: "pianokeys")
                    .resizable()
                    .scaledToFit()
            case .ukulele:
                Image(uiImage: CifraClubTemplates.ukulele)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
            case .cavaquinho:
                Image(uiImage: CifraClubTemplates.cavaco)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
            case .unknown:
                Image(systemName: "music.note")
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

/// Raster template so UIKit tints these like SF Symbols.
private enum CifraClubTemplates {
    static let ukulele = make(outline: CifraClubUkuleleBodyShape(), bar: CifraClubUkuleleBarShape())
    static let cavaco = make(outline: CifraClubCavacoBodyShape(), bar: CifraClubCavacoBarShape())

    private static func make<Outline: Shape, Bar: Shape>(outline: Outline, bar: Bar) -> UIImage {
        let size = CGSize(width: 28, height: 28)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 3
        let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
            let ctx = rendererContext.cgContext
            ctx.setFillColor(UIColor.black.cgColor)
            let rect = CGRect(origin: .zero, size: size)
            ctx.addPath(outline.path(in: rect).cgPath)
            ctx.fillPath(using: .evenOdd)
            ctx.addPath(bar.path(in: rect).cgPath)
            ctx.fillPath()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }
}

private struct CifraClubUkuleleBarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 7.9900, y: 12.4750))
        p.addCurve(to: CGPoint(x: 7.2830, y: 12.4750), control1: CGPoint(x: 7.7948, y: 12.2798), control2: CGPoint(x: 7.4782, y: 12.2798))
        p.addLine(to: CGPoint(x: 6.9300, y: 12.8280))
        p.addCurve(to: CGPoint(x: 6.9300, y: 13.5350), control1: CGPoint(x: 6.7348, y: 13.0232), control2: CGPoint(x: 6.7348, y: 13.3398))
        p.addLine(to: CGPoint(x: 10.4650, y: 17.0710))
        p.addCurve(to: CGPoint(x: 11.1720, y: 17.0710), control1: CGPoint(x: 10.6602, y: 17.2662), control2: CGPoint(x: 10.9768, y: 17.2662))
        p.addLine(to: CGPoint(x: 11.5260, y: 16.7170))
        p.addCurve(to: CGPoint(x: 11.5260, y: 16.0100), control1: CGPoint(x: 11.7212, y: 16.5218), control2: CGPoint(x: 11.7212, y: 16.2052))
        p.closeSubpath()
        return p.scaledToFit(rect, viewBox: 24)
    }
}

private struct CifraClubUkuleleBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 19.6680, y: 1.7000))
        p.addCurve(to: CGPoint(x: 20.3953, y: 1.3167), control1: CGPoint(x: 19.8443, y: 1.4739), control2: CGPoint(x: 20.1091, y: 1.3343))
        p.addCurve(to: CGPoint(x: 21.1640, y: 1.6080), control1: CGPoint(x: 20.6814, y: 1.2991), control2: CGPoint(x: 20.9614, y: 1.4052))
        p.addLine(to: CGPoint(x: 22.3910, y: 2.8340))
        p.addCurve(to: CGPoint(x: 22.6818, y: 3.6030), control1: CGPoint(x: 22.5937, y: 3.0368), control2: CGPoint(x: 22.6996, y: 3.3168))
        p.addCurve(to: CGPoint(x: 22.2980, y: 4.3300), control1: CGPoint(x: 22.6640, y: 3.8891), control2: CGPoint(x: 22.5242, y: 4.1539))
        p.addLine(to: CGPoint(x: 20.7070, y: 5.5680))
        p.addCurve(to: CGPoint(x: 19.6150, y: 5.6580), control1: CGPoint(x: 20.3933, y: 5.8125), control2: CGPoint(x: 19.9645, y: 5.8478))
        p.addLine(to: CGPoint(x: 17.8100, y: 7.4630))
        p.addQuadCurve(to: CGPoint(x: 18.6960, y: 8.6310), control: CGPoint(x: 18.2880, y: 8.0190))
        p.addLine(to: CGPoint(x: 18.8130, y: 8.8070))
        p.addCurve(to: CGPoint(x: 18.9470, y: 13.0300), control1: CGPoint(x: 19.6581, y: 10.0743), control2: CGPoint(x: 19.7101, y: 11.7116))
        p.addLine(to: CGPoint(x: 18.6670, y: 13.5130))
        p.addCurve(to: CGPoint(x: 12.9700, y: 20.9290), control1: CGPoint(x: 17.0985, y: 16.2222), control2: CGPoint(x: 15.1834, y: 18.7152))
        p.addCurve(to: CGPoint(x: 8.5650, y: 21.5450), control1: CGPoint(x: 11.8037, y: 22.0944), control2: CGPoint(x: 10.0063, y: 22.3457))
        p.addCurve(to: CGPoint(x: 2.4550, y: 15.4340), control1: CGPoint(x: 5.9981, y: 20.1179), control2: CGPoint(x: 3.8817, y: 18.0011))
        p.addCurve(to: CGPoint(x: 3.0700, y: 11.0300), control1: CGPoint(x: 1.6550, y: 13.9940), control2: CGPoint(x: 1.9050, y: 12.1940))
        p.addCurve(to: CGPoint(x: 10.4860, y: 5.3320), control1: CGPoint(x: 5.2837, y: 8.8163), control2: CGPoint(x: 7.7768, y: 6.9008))
        p.addLine(to: CGPoint(x: 10.9690, y: 5.0520))
        p.addCurve(to: CGPoint(x: 15.1920, y: 5.1860), control1: CGPoint(x: 12.2874, y: 4.2889), control2: CGPoint(x: 13.9247, y: 4.3409))
        p.addLine(to: CGPoint(x: 15.3680, y: 5.3030))
        p.addQuadCurve(to: CGPoint(x: 16.5370, y: 6.1900), control: CGPoint(x: 15.9810, y: 5.7120))
        p.addLine(to: CGPoint(x: 18.3430, y: 4.3840))
        p.addCurve(to: CGPoint(x: 18.4310, y: 3.2910), control1: CGPoint(x: 18.1522, y: 4.0346), control2: CGPoint(x: 18.1867, y: 3.6053))
        p.closeSubpath()
        p.move(to: CGPoint(x: 15.2580, y: 7.4680))
        p.addCurve(to: CGPoint(x: 14.3680, y: 6.8020), control1: CGPoint(x: 14.9739, y: 7.2297), control2: CGPoint(x: 14.6768, y: 7.0073))
        p.addLine(to: CGPoint(x: 14.1930, y: 6.6850))
        p.addCurve(to: CGPoint(x: 11.8700, y: 6.6110), control1: CGPoint(x: 13.4959, y: 6.2199), control2: CGPoint(x: 12.5952, y: 6.1913))
        p.addLine(to: CGPoint(x: 11.3870, y: 6.8910))
        p.addCurve(to: CGPoint(x: 4.3420, y: 12.3030), control1: CGPoint(x: 8.8134, y: 8.3810), control2: CGPoint(x: 6.4450, y: 10.2004))
        p.addCurve(to: CGPoint(x: 4.0270, y: 14.5610), control1: CGPoint(x: 3.7438, y: 12.9005), control2: CGPoint(x: 3.6151, y: 13.8226))
        p.addCurve(to: CGPoint(x: 9.4380, y: 19.9720), control1: CGPoint(x: 5.2906, y: 16.8341), control2: CGPoint(x: 7.1649, y: 18.7084))
        p.addCurve(to: CGPoint(x: 11.6960, y: 19.6570), control1: CGPoint(x: 10.1780, y: 20.3820), control2: CGPoint(x: 11.1000, y: 20.2530))
        p.addCurve(to: CGPoint(x: 17.1080, y: 12.6120), control1: CGPoint(x: 13.7986, y: 17.5540), control2: CGPoint(x: 15.6180, y: 15.1856))
        p.addLine(to: CGPoint(x: 17.3880, y: 12.1290))
        p.addCurve(to: CGPoint(x: 17.3150, y: 9.8060), control1: CGPoint(x: 17.8080, y: 11.4040), control2: CGPoint(x: 17.7797, y: 10.5032))
        p.addLine(to: CGPoint(x: 17.1970, y: 9.6310))
        p.addCurve(to: CGPoint(x: 16.5320, y: 8.7410), control1: CGPoint(x: 16.9920, y: 9.3222), control2: CGPoint(x: 16.7700, y: 9.0251))
        p.addLine(to: CGPoint(x: 15.0620, y: 10.2110))
        p.addCurve(to: CGPoint(x: 14.1262, y: 12.5070), control1: CGPoint(x: 15.3193, y: 11.1007), control2: CGPoint(x: 14.9321, y: 12.0507))
        p.addCurve(to: CGPoint(x: 11.6759, y: 12.1283), control1: CGPoint(x: 13.3202, y: 12.9633), control2: CGPoint(x: 12.3064, y: 12.8067))
        p.addCurve(to: CGPoint(x: 11.4769, y: 9.6569), control1: CGPoint(x: 11.0453, y: 11.4499), control2: CGPoint(x: 10.9630, y: 10.4274))
        p.addCurve(to: CGPoint(x: 13.8350, y: 8.8910), control1: CGPoint(x: 11.9908, y: 8.8864), control2: CGPoint(x: 12.9664, y: 8.5695))
        p.closeSubpath()
        return p.scaledToFit(rect, viewBox: 24)
    }
}

private struct CifraClubCavacoBarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 7.7880, y: 11.9730))
        p.addCurve(to: CGPoint(x: 8.4950, y: 11.9730), control1: CGPoint(x: 7.9832, y: 11.7778), control2: CGPoint(x: 8.2998, y: 11.7778))
        p.addLine(to: CGPoint(x: 12.0300, y: 15.5090))
        p.addCurve(to: CGPoint(x: 12.0300, y: 16.2160), control1: CGPoint(x: 12.2252, y: 15.7042), control2: CGPoint(x: 12.2252, y: 16.0208))
        p.addLine(to: CGPoint(x: 11.6760, y: 16.5700))
        p.addCurve(to: CGPoint(x: 10.9690, y: 16.5700), control1: CGPoint(x: 11.4808, y: 16.7652), control2: CGPoint(x: 11.1642, y: 16.7652))
        p.addLine(to: CGPoint(x: 7.4340, y: 13.0350))
        p.addCurve(to: CGPoint(x: 7.4340, y: 12.3280), control1: CGPoint(x: 7.2388, y: 12.8398), control2: CGPoint(x: 7.2388, y: 12.5232))
        p.closeSubpath()
        return p.scaledToFit(rect, viewBox: 24)
    }
}

private struct CifraClubCavacoBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 19.6670, y: 1.7000))
        p.addCurve(to: CGPoint(x: 20.3947, y: 1.3162), control1: CGPoint(x: 19.8433, y: 1.4736), control2: CGPoint(x: 20.1083, y: 1.3338))
        p.addCurve(to: CGPoint(x: 21.1640, y: 1.6080), control1: CGPoint(x: 20.6812, y: 1.2986), control2: CGPoint(x: 20.9613, y: 1.4049))
        p.addLine(to: CGPoint(x: 22.3910, y: 2.8340))
        p.addCurve(to: CGPoint(x: 22.6813, y: 3.6032), control1: CGPoint(x: 22.5936, y: 3.0369), control2: CGPoint(x: 22.6993, y: 3.3170))
        p.addCurve(to: CGPoint(x: 22.2970, y: 4.3300), control1: CGPoint(x: 22.6633, y: 3.8894), control2: CGPoint(x: 22.5234, y: 4.1540))
        p.addLine(to: CGPoint(x: 20.7070, y: 5.5680))
        p.addCurve(to: CGPoint(x: 19.6160, y: 5.6570), control1: CGPoint(x: 20.3933, y: 5.8117), control2: CGPoint(x: 19.9651, y: 5.8467))
        p.addLine(to: CGPoint(x: 18.0460, y: 7.2250))
        p.addCurve(to: CGPoint(x: 19.7450, y: 10.8070), control1: CGPoint(x: 18.9300, y: 8.2850), control2: CGPoint(x: 19.6010, y: 9.5500))
        p.addCurve(to: CGPoint(x: 19.3090, y: 13.1160), control1: CGPoint(x: 19.8290, y: 11.5490), control2: CGPoint(x: 19.7390, y: 12.3680))
        p.addCurve(to: CGPoint(x: 17.2790, y: 14.7440), control1: CGPoint(x: 18.8720, y: 13.8740), control2: CGPoint(x: 18.1660, y: 14.4180))
        p.addCurve(to: CGPoint(x: 16.2490, y: 16.6690), control1: CGPoint(x: 16.5750, y: 15.0020), control2: CGPoint(x: 16.4690, y: 15.5190))
        p.addLine(to: CGPoint(x: 16.2470, y: 16.6700))
        p.addCurve(to: CGPoint(x: 14.5950, y: 19.8640), control1: CGPoint(x: 15.9870, y: 18.0350), control2: CGPoint(x: 15.4190, y: 19.1100))
        p.addCurve(to: CGPoint(x: 11.6850, y: 21.0640), control1: CGPoint(x: 13.7700, y: 20.6180), control2: CGPoint(x: 12.7500, y: 20.9940))
        p.addCurve(to: CGPoint(x: 5.5600, y: 18.4400), control1: CGPoint(x: 9.5870, y: 21.2020), control2: CGPoint(x: 7.2870, y: 20.1660))
        p.addCurve(to: CGPoint(x: 2.9360, y: 12.3150), control1: CGPoint(x: 3.8340, y: 16.7130), control2: CGPoint(x: 2.7980, y: 14.4130))
        p.addCurve(to: CGPoint(x: 4.1360, y: 9.4050), control1: CGPoint(x: 3.0060, y: 11.2500), control2: CGPoint(x: 3.3820, y: 10.2300))
        p.addCurve(to: CGPoint(x: 7.3300, y: 7.7520), control1: CGPoint(x: 4.8890, y: 8.5810), control2: CGPoint(x: 5.9640, y: 8.0140))
        p.addCurve(to: CGPoint(x: 9.2560, y: 6.7220), control1: CGPoint(x: 8.4800, y: 7.5320), control2: CGPoint(x: 8.9970, y: 7.4260))
        p.addCurve(to: CGPoint(x: 10.8840, y: 4.6920), control1: CGPoint(x: 9.5820, y: 5.8340), control2: CGPoint(x: 10.1260, y: 5.1290))
        p.addCurve(to: CGPoint(x: 13.1930, y: 4.2550), control1: CGPoint(x: 11.6320, y: 4.2620), control2: CGPoint(x: 12.4510, y: 4.1700))
        p.addCurve(to: CGPoint(x: 16.7720, y: 5.9530), control1: CGPoint(x: 14.4430, y: 4.3980), control2: CGPoint(x: 15.7080, y: 5.0680))
        p.addLine(to: CGPoint(x: 18.3420, y: 4.3840))
        p.addCurve(to: CGPoint(x: 18.4300, y: 3.2910), control1: CGPoint(x: 18.1512, y: 4.0346), control2: CGPoint(x: 18.1857, y: 3.6053))
        p.closeSubpath()
        p.move(to: CGPoint(x: 12.9900, y: 6.0440))
        p.addCurve(to: CGPoint(x: 11.7840, y: 6.2510), control1: CGPoint(x: 12.5310, y: 5.9920), control2: CGPoint(x: 12.1200, y: 6.0580))
        p.addCurve(to: CGPoint(x: 10.9470, y: 7.3420), control1: CGPoint(x: 11.4530, y: 6.4420), control2: CGPoint(x: 11.1540, y: 6.7790))
        p.addCurve(to: CGPoint(x: 7.6690, y: 9.5210), control1: CGPoint(x: 10.2810, y: 9.1550), control2: CGPoint(x: 8.5730, y: 9.3480))
        p.addCurve(to: CGPoint(x: 5.4650, y: 10.6210), control1: CGPoint(x: 6.6090, y: 9.7240), control2: CGPoint(x: 5.9090, y: 10.1360))
        p.addCurve(to: CGPoint(x: 4.7330, y: 12.4340), control1: CGPoint(x: 5.0230, y: 11.1040), control2: CGPoint(x: 4.7800, y: 11.7210))
        p.addCurve(to: CGPoint(x: 6.8340, y: 17.1670), control1: CGPoint(x: 4.6370, y: 13.8910), control2: CGPoint(x: 5.3770, y: 15.7100))
        p.addCurve(to: CGPoint(x: 11.5680, y: 19.2690), control1: CGPoint(x: 8.2920, y: 18.6250), control2: CGPoint(x: 10.1110, y: 19.3650))
        p.addCurve(to: CGPoint(x: 13.3810, y: 18.5370), control1: CGPoint(x: 12.2810, y: 19.2220), control2: CGPoint(x: 12.8980, y: 18.9790))
        p.addCurve(to: CGPoint(x: 14.4810, y: 16.3320), control1: CGPoint(x: 13.8660, y: 18.0930), control2: CGPoint(x: 14.2780, y: 17.3940))
        p.addCurve(to: CGPoint(x: 16.6600, y: 13.0550), control1: CGPoint(x: 14.6540, y: 15.4280), control2: CGPoint(x: 14.8470, y: 13.7210))
        p.addCurve(to: CGPoint(x: 17.7500, y: 12.2180), control1: CGPoint(x: 17.2230, y: 12.8480), control2: CGPoint(x: 17.5600, y: 12.5490))
        p.addCurve(to: CGPoint(x: 17.9570, y: 11.0120), control1: CGPoint(x: 17.9440, y: 11.8820), control2: CGPoint(x: 18.0100, y: 11.4710))
        p.addCurve(to: CGPoint(x: 16.7680, y: 8.5050), control1: CGPoint(x: 17.8690, y: 10.2400), control2: CGPoint(x: 17.4370, y: 9.3420))
        p.addLine(to: CGPoint(x: 15.0620, y: 10.2120))
        p.addCurve(to: CGPoint(x: 14.1601, y: 12.4930), control1: CGPoint(x: 15.3180, y: 11.0891), control2: CGPoint(x: 14.9467, y: 12.0281))
        p.addCurve(to: CGPoint(x: 11.7270, y: 12.1830), control1: CGPoint(x: 13.3736, y: 12.9578), control2: CGPoint(x: 12.3719, y: 12.8302))
        p.addCurve(to: CGPoint(x: 11.4597, y: 9.6931), control1: CGPoint(x: 11.0650, y: 11.5184), control2: CGPoint(x: 10.9539, y: 10.4830))
        p.addCurve(to: CGPoint(x: 13.8330, y: 8.8940), control1: CGPoint(x: 11.9655, y: 8.9031), control2: CGPoint(x: 12.9524, y: 8.5708))
        p.addLine(to: CGPoint(x: 15.4930, y: 7.2330))
        p.addCurve(to: CGPoint(x: 12.9900, y: 6.0440), control1: CGPoint(x: 14.6530, y: 6.5630), control2: CGPoint(x: 13.7540, y: 6.1320))
        p.closeSubpath()
        return p.scaledToFit(rect, viewBox: 24)
    }
}

private extension Path {
    func scaledToFit(_ rect: CGRect, viewBox: CGFloat) -> Path {
        applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / viewBox, y: rect.height / viewBox)
        )
    }
}
