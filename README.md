# Cifras

Leitor de cifras do [Cifra Club](https://www.cifraclub.com.br) para Mac e iPhone. A biblioteca fica no aparelho, a leitura não tem anúncio, e o mesmo núcleo (`MacCifras/`) serve os dois apps.

No Mac, a Biblioteca junta o que você acabou de abrir, os favoritos e os artistas. A cifra abre em tela cheia, com o tom em verde e o mini player do Spotify embaixo.

![Biblioteca no Mac: continuar de onde parou, favoritos e artistas](docs/screenshots/biblioteca.png)

A página do artista lista o catálogo, com filtro por letra e as mais tocadas na frente.

![Página do artista Djavan, com filtro por letra](docs/screenshots/artista.png)

A lupa (ou ⌥Space) abre a busca. Com um nome no campo, a lista mistura o que já está salvo e o catálogo do Cifra Club.

![Busca por djavan, com artistas e músicas](docs/screenshots/mac-busca.png)

Na leitura, os acordes acompanham a letra. As setas trocam de página. O player do Spotify fica no canto, quando a conta Premium está conectada.

![Leitor com a cifra de Vive, do Djavan](docs/screenshots/leitor.png)

**M** abre o menu da cifra: tom, instrumento, metrônomo e leitura (colunas, fonte, tablatura, diagramas, scroll).

![Menu de controles da cifra, com ensaio, tempo e leitura](docs/screenshots/mac-controles.png)

O metrônomo fica nesse mesmo painel. O play marca o tempo, o slider define o BPM e o tap tempo acompanha o toque.

![Metrônomo tocando a 240 BPM, com a batida acesa](docs/screenshots/mac-metronomo.png)

Com Diagramas ligado, o shape de cada acorde aparece ao lado da letra. O instrumento do menu troca o desenho: Violão / Guitarra ou Teclado.

![Shapes de violão ao lado da cifra](docs/screenshots/mac-acordes-violao.png)

![Shapes de teclado ao lado da cifra](docs/screenshots/mac-acordes-teclado.png)

**T** abre o afinador. O mostrador espera o microfone e a corda.

![Afinador sobre a cifra](docs/screenshots/mac-afinador.png)

## No Mac

1. Busque com a lupa da toolbar ou com ⌥Space. O resultado mistura o que já está salvo e o catálogo do Cifra Club.
2. Ou cole um link (⌘V). No Safari, ⌥⌘C traz a aba atual.
3. Com a cifra aberta, **M** abre o inspector: tom, metrônomo e leitura (colunas, fonte, tablatura, diagramas, scroll).
4. **T** abre o afinador. **H** abre a ajuda com o restante dos atalhos.
5. O coração e as playlists ficam no menu do inspector. Dentro de uma playlist, o modo performance passa para a próxima cifra sem voltar à lista.

Só o tom fica gravado por música. Instrumento, fonte, metrônomo e o que aparece na cifra valem para todas.

## No iPhone

O app tem cinco abas: **Biblioteca**, **Artistas**, **Afinador**, **Metrônomo** e **Configurações**. A busca é a lupa da Biblioteca. No Safari, Compartilhar → Cifras importa a página aberta.

A leitura é uma coluna contínua. O menu da cifra, os shapes de violão e de teclado, o afinador e o metrônomo repetem o que o Mac mostra acima. Favoritos, playlists, performance e Spotify seguem juntos. Detalhes de build e do que ainda é só do desktop: [docs/IOS.md](docs/IOS.md).

## Build

```bash
./Scripts/relaunch-app.sh debug    # Mac
./Scripts/relaunch-ios.sh          # iPhone "Dener"
```

Comandos, testes e o pacote `.app`: [docs/BUILD.md](docs/BUILD.md).

Os nomes do domínio (cifra, transpose, biblioteca, playlist) estão em [CONTEXT.md](CONTEXT.md).
