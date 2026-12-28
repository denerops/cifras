import MacCifrasCore
import SwiftUI

/// Toolbar control: aggregate ring; click expands a list of in-flight artist downloads.
struct ArtistDownloadToolbarItem: View {
    let downloads: [ArtistDownloadProgress]
    @State private var isExpanded = false

    private var aggregate: ArtistDownloadProgress? {
        ArtistDownloadProgress.aggregate(of: downloads)
    }

    var body: some View {
        Button {
            isExpanded.toggle()
        } label: {
            if let aggregate {
                ArtistDownloadProgressRing(progress: aggregate, size: 18, iconSize: 9)
            }
        }
        .buttonStyle(.plain)
        .help(aggregate?.statusText ?? "Downloads")
        .accessibilityLabel(aggregate?.statusText ?? "Downloads")
        .popover(isPresented: $isExpanded, arrowEdge: .bottom) {
            ArtistDownloadListPopover(downloads: downloads)
        }
        .onChange(of: downloads.isEmpty) { _, empty in
            if empty { isExpanded = false }
        }
    }
}

struct ArtistDownloadProgressRing: View {
    let progress: ArtistDownloadProgress
    var size: CGFloat = 18
    var iconSize: CGFloat = 9

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.28), lineWidth: 2)

            Circle()
                .trim(from: 0, to: progress.fractionComplete)
                .stroke(
                    AppTheme.accent,
                    style: StrokeStyle(lineWidth: 2, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.2), value: progress.completed)

            Image(systemName: progress.fractionComplete >= 1 ? "checkmark" : "arrow.down")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(AppTheme.accent)
        }
        .frame(width: size, height: size)
    }
}

private struct ArtistDownloadListPopover: View {
    let downloads: [ArtistDownloadProgress]

    private var listHeight: CGFloat {
        min(CGFloat(max(downloads.count, 1)) * 60, 320)
    }

    private var popoverHeight: CGFloat {
        downloads.isEmpty ? 42 + 32 : 42 + listHeight + 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Downloads")
                .font(.headline)
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            if downloads.isEmpty {
                Text("Nenhum download em andamento")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(downloads) { item in
                            HStack(spacing: 12) {
                                ArtistDownloadProgressRing(progress: item, size: 22, iconSize: 10)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.artistName)
                                        .font(.body.weight(.medium))
                                        .lineLimit(1)
                                    Text(item.countText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }

                                Spacer(minLength: 8)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)

                            if item.id != downloads.last?.id {
                                Divider().padding(.leading, 48)
                            }
                        }
                    }
                    .padding(.bottom, 6)
                }
                .frame(height: listHeight)
            }
        }
        .frame(width: 280, height: popoverHeight)
    }
}
