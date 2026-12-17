import MacCifrasCore
import SwiftUI

/// Full artist index: recent artists, then one chip per initial letter.
struct ArtistsListView: View {
    @Bindable var model: AppViewModel
    @State private var selectedInitial: String?

    private var availableInitials: [String] {
        var letters = Set<Character>()
        for artist in model.artists {
            if let letter = SearchText.initialLetter(for: artist.name) {
                letters.insert(letter)
            }
        }
        return letters.sorted().map(String.init)
    }

    private var visibleArtists: [StoredArtist] {
        guard let selectedInitial else { return model.recentArtists }
        return model.artists.filter {
            SearchText.initialLetter(for: $0.name).map(String.init) == selectedInitial
        }
    }

    var body: some View {
        ZStack {
            LibraryAtmosphere()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    pageTitle
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                    if model.isLibraryLoading {
                        ProgressView()
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                    } else if model.artists.isEmpty {
                        ContentUnavailableView(
                            "Nenhum artista",
                            systemImage: "person.2",
                            description: Text("Os artistas das cifras salvas aparecem aqui.")
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                        .padding(.horizontal, 16)
                    } else {
                        letterBar
                            .padding(.horizontal, 16)

                        if visibleArtists.isEmpty {
                            ContentUnavailableView(
                                "Nenhum artista",
                                systemImage: "person.2",
                                description: Text("Nenhum artista começa com essa letra.")
                            )
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                            .padding(.horizontal, 16)
                        } else {
                            LibraryGlassList(items: visibleArtists) { artist in
                                ArtistRow(model: model, artist: artist) {
                                    model.openArtist(artist)
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                    }
                }
                .padding(.vertical, 8)
            }
            .scrollContentBackground(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: availableInitials) { _, letters in
            if let selectedInitial, !letters.contains(selectedInitial) {
                self.selectedInitial = nil
            }
        }
    }

    private var pageTitle: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Artistas")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
            if !model.activeArtistDownloads.isEmpty {
                ArtistDownloadToolbarItem(downloads: model.activeArtistDownloads)
            }
        }
    }

    private var letterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterTag(title: "Recentes", isSelected: selectedInitial == nil) {
                    selectedInitial = nil
                }
                ForEach(availableInitials, id: \.self) { letter in
                    filterTag(title: letter, isSelected: selectedInitial == letter) {
                        selectedInitial = letter
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func filterTag(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? Color.black.opacity(0.9) : .primary)
                .background {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(AppTheme.accent)
                    } else {
                        Capsule(style: .continuous)
                            .fill(.white.opacity(0.06))
                    }
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(.white.opacity(isSelected ? 0 : 0.08), lineWidth: 1)
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.interactivePill)
    }
}
