import SwiftUI
import MacCifrasCore

struct ArtistView: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist

    @State private var headerAppeared = false
    @State private var backdropImage: NSImage?

    private var songs: [StoredSongSummary] {
        model.songs(for: artist)
    }

    private var resolvedArtist: StoredArtist {
        model.artists.first(where: { $0.id == artist.id }) ?? artist
    }

    private var coverURL: URL? {
        resolvedArtist.imageURL.map(ArtistArtwork.coverURL(from:))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if songs.isEmpty {
                    ContentUnavailableView(
                        "Sem músicas",
                        systemImage: "music.note",
                        description: Text("Este artista ainda não tem cifras salvas.")
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .glassEffect(.regular, in: .rect(cornerRadius: 18))
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(songs) { song in
                            SongRow(song: song) {
                                model.openStoredSong(song)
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
                Text(songs.count == 1 ? "1 música salva" : "\(songs.count) músicas salvas")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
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
