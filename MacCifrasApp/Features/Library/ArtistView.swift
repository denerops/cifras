import AppKit
import SwiftUI
import MacCifrasCore

struct ArtistView: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist

    @State private var headerAppeared = false
    @State private var backdropImage: NSImage?
    @State private var isSyncingCatalog = false

    private var songs: [ArtistSongListItem] {
        model.songList(for: artist)
    }

    private var resolvedArtist: StoredArtist {
        model.artists.first(where: { $0.id == artist.id }) ?? artist
    }

    private var coverURL: URL? {
        resolvedArtist.imageURL.map(ArtistArtwork.coverURL(from:))
    }

    private var headerCountText: String {
        let total = max(songs.count, resolvedArtist.listCount)
        let downloaded = resolvedArtist.songCount
        if total == 0 {
            return "Nenhuma música"
        }
        if downloaded == total {
            return total == 1 ? "1 música" : "\(total) músicas"
        }
        return "\(total) músicas · \(downloaded) salvas"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if songs.isEmpty {
                    ContentUnavailableView(
                        isSyncingCatalog ? "Buscando cifras…" : "Sem músicas",
                        systemImage: "music.note",
                        description: Text(
                            isSyncingCatalog
                                ? "Carregando a lista completa deste artista."
                                : "Este artista ainda não tem cifras na biblioteca."
                        )
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .glassEffect(.regular, in: .rect(cornerRadius: 18))
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(songs) { song in
                            ArtistSongRow(song: song) {
                                model.openArtistSong(song)
                            }
                            if song.id != songs.last?.id {
                                Divider().opacity(0.35).padding(.leading, 12)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .glassEffect(.regular, in: .rect(cornerRadius: 16))
                }
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background {
            ZStack {
                LibraryAtmosphere()
                blurredBackdrop
            }
            .ignoresSafeArea()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: artist.id) {
            await model.ensureArtistArtwork(artist)
            await loadBackdrop()
            withAnimation(.easeOut(duration: 0.35)) {
                headerAppeared = true
            }
            isSyncingCatalog = true
            await model.ensureArtistCatalog(artist)
            isSyncingCatalog = false
        }
        .task(id: coverURL?.absoluteString) {
            await loadBackdrop()
        }
    }

    private func loadBackdrop() async {
        guard let coverURL else {
            backdropImage = nil
            return
        }
        if let cached = ArtistImageCache.image(for: coverURL) {
            backdropImage = cached
            return
        }
        backdropImage = await ArtistImageCache.image(from: coverURL)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            ArtistAvatar(
                name: resolvedArtist.name,
                imageURL: resolvedArtist.imageURL,
                size: 88
            )
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)

            VStack(alignment: .leading, spacing: 6) {
                Text(resolvedArtist.name)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                HStack(spacing: 8) {
                    Text(headerCountText)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    if isSyncingCatalog {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .opacity(headerAppeared ? 1 : 0)
        .offset(y: headerAppeared ? 0 : 8)
    }

    @ViewBuilder
    private var blurredBackdrop: some View {
        let image = backdropImage ?? coverURL.flatMap { ArtistImageCache.image(for: $0) }
        if let image {
            // GeometryReader keeps the image from expanding layout.
            GeometryReader { geo in
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 32, opaque: true)
                    .scaleEffect(1.35)
                    .opacity(0.42)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            colors: [
                                AppTheme.canvas.opacity(0.35),
                                AppTheme.canvas.opacity(0.72),
                                AppTheme.canvas.opacity(0.94),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct ArtistSongRow: View {
    let song: ArtistSongListItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(song.isDownloaded ? "Salva neste Mac" : "Toque para baixar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if song.isDownloaded, !song.key.isEmpty {
                    Text(song.key)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Image(systemName: song.isDownloaded ? "chevron.right" : "arrow.down.circle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
