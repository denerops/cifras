# Cifras

Leitor de cifras do Cifra Club para macOS e iOS: biblioteca local, abertura por URL e leitura com transpose e tablatura.

## Language

**Cifra**:
Documento de uma música com acordes alinhados à letra (e opcionalmente tablatura).
_Avoid_: Chord sheet, song sheet

**SongDocument**:
A cifra carregada para leitura e persistência — metadados, tokens do corpo e diagramas de acorde.
_Avoid_: Song, score, model

**CifraToken**:
Unidade do corpo da cifra (texto, acorde, quebra de linha, ou equivalentes dentro de tablatura).
_Avoid_: Span, fragment

**Tablatura**:
Bloco de cifras de cordas (staff) que pode ir junto da cifra; às vezes ainda chega como texto legado sem marcação.
_Avoid_: Tab block, ASCII tab

**Transpose**:
Deslocamento da tonalidade da cifra em semitons, aplicado aos nomes de acorde na leitura. É o único ajuste lembrado por música.
_Avoid_: Capo shift, key change (quando for só o controle do leitor)

**Biblioteca**:
Coleção local de cifras já abertas, artistas, favoritos e playlists. No app, é o nome da tela inicial.
_Avoid_: Cache (só o armazenamento), catalog, Home

**Artista**:
Quem assina as cifras. A página mostra as músicas salvas e, depois da sincronização, o catálogo do Cifra Club ainda não baixado.
_Avoid_: Band page, profile

**Recentes**:
Cifras já abertas, da mais nova para a mais antiga. Na Biblioteca aparecem as dez últimas; a página Recentes agrupa em Hoje, Esta semana e Antes.
_Avoid_: History, queue

**Favorito**:
Cifra marcada com o coração. A ordem é a da marcação (`added_at`), não a do título.
_Avoid_: Like, star, bookmark (bookmark é playlist)

**Playlist**:
Lista nomeada de cifras, com ordem própria. Abrir uma música daqui entra em performance.
_Avoid_: Folder, setlist (como tipo separado)

**Performance**:
Leitura de uma playlist em sequência: próxima e anterior sem voltar à lista.
_Avoid_: Concert mode, queue player

**PagePaginator**:
Empacotamento do corpo da cifra em páginas e colunas no Mac, tratando blocos de tablatura como unidades atômicas. No iPhone a leitura é uma coluna contínua.
_Avoid_: Layout engine, renderer

**Metrônomo**:
Clique agendado no relógio de áudio, com acentuação na cabeça do compasso. O BPM vale para todas as cifras.
_Avoid_: Click track (como arquivo), timer

**Afinador**:
Estimativa de nota pelo microfone. No Mac abre pelo atalho T; no iPhone é uma aba, com alvos das cordas do violão.
_Avoid_: Tuner sheet (como nome de produto)

**Partitura**:
A música escrita em pautas, com alturas e durações, desenhada pelo app. Convive com a cifra da mesma música; o transpose em semitons vale para as duas.
_Avoid_: PDF, imagem de partitura, score (esse nome não é o documento da cifra)
