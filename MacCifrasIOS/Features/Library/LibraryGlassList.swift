import SwiftUI

/// Flat library rows. The plate used to be Liquid Glass; these screens now sit
/// on the black canvas, in the same rhythm as a music-app track list.
struct LibraryGlassList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    var cornerRadius: CGFloat = 16
    @ViewBuilder var row: (Item) -> Row

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { item in
                row(item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LibraryMediaRow: View {
    let title: String
    var subtitle: String
    var imageURL: URL? = nil
    var imageName: String = ""
    var symbol: String? = nil
    var saved: Bool = false
    var trailingText: String? = nil
    var trailingSymbol: String? = nil
    /// Artist artwork belongs on artist rows; song rows can opt out.
    var showsCover: Bool = true

    var body: some View {
        HStack(spacing: 12) {
            if showsCover {
                cover
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if saved {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption)
                            .foregroundStyle(AppTheme.accent)
                    }
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 12)

            if let trailingText, !trailingText.isEmpty {
                Text(trailingText)
                    .font(.subheadline.weight(.medium).monospaced())
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .frame(width: 24)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityRowLabel)
    }

    private var accessibilityRowLabel: String {
        var parts = [title, subtitle]
        if let trailingText, !trailingText.isEmpty {
            parts.append(trailingText)
        }
        if saved {
            parts.append("baixada")
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var cover: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                }
        } else {
            ArtistAvatar(
                name: imageName.isEmpty ? title : imageName,
                imageURL: imageURL,
                size: 48
            )
        }
    }
}
