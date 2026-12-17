# Cifras — iPhone

Cliente SwiftUI que usa o mesmo núcleo do Mac (`MacCifras/`). A interface fica em `MacCifrasIOS/` e não mexe em `MacCifrasApp/`.

Build e instalação no aparelho: [BUILD.md](BUILD.md).

## Abas

| Aba | O que faz |
|-----|-----------|
| Biblioteca | Continuar, favoritos, recentes, artistas recentes e playlists. A lupa abre a busca. |
| Artistas | Lista alfabética com filtro por letra. |
| Afinador | Afinador de cordas pelo microfone, com alvos de violão. |
| Metrônomo | Clique no relógio de áudio, tap tempo e compasso. |
| Configurações | O que a cifra mostra, tela ligada, colar link, abrir URL, backup e a ajuda. |

Recentes, favoritos, artista e playlist abrem em página própria, por cima da aba. O título rola com a lista. Voltar é o gesto da borda.

## Leitura

Uma coluna, com a letra quebrando na largura do telefone. Toque num acorde para o diagrama. O botão de controles (canto superior direito) reúne tom, metrônomo, favorito e o modo da cifra (completa, só letra, só acordes).

Numa playlist, o modo performance mostra anterior e próxima sem sair da cifra.

O mini player do Spotify usa a mesma conta Premium do Mac (OAuth PKCE + Web API).

## Trazer uma cifra

- Lupa na Biblioteca: o que já está salvo e, a partir de duas letras, o Cifra Club. Quando a busca não traz foto, o app usa a imagem do artista já salvo ou a página do perfil.
- Configurações → Colar link, ou Abrir URL.
- Safari → Compartilhar → **Cifras**. Se o destino não aparecer, Editar na folha de compartilhamento e ativar. O link vira `maccifras://open?url=…`.

## O que continua só no Mac

- Atalho ⌥⌘C na aba do Safari
- Leitura em páginas e em 1, 2 ou 3 colunas
- Spotlight com ⌥Space e a ajuda com **H**
- Afinador pelo atalho **T** (no iPhone ele é uma aba)

`Package.swift` segue só para macOS. `swift build` e `./Scripts/relaunch-app.sh` não compilam o app do iPhone.
