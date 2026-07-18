import SwiftUI
import MacCifrasCore

struct ArtistView: View {
    @Bindable var model: AppViewModel
    let artist: StoredArtist

    private var songs: [StoredSongSummary] {
        model.songs(for: artist)
    }

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(songs.count == 1 ? "1 música salva" : "\(songs.count) músicas salvas")
                        .font(.callout)
                        .foregroundStyle(.secondary)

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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
