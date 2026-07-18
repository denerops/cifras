# Mac Cifras

Leitor de cifras do Cifra Club para macOS: biblioteca local, abertura por URL e leitura com transpose e tablatura.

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
Deslocamento da tonalidade da cifra em semitons, aplicado aos nomes de acorde na leitura.
_Avoid_: Capo shift, key change (quando for só o controle do leitor)

**Biblioteca**:
Coleção local de cifras já abertas, indexada por artista e acesso recente.
_Avoid_: Cache (só o armazenamento), catalog

**PagePaginator**:
Empacotamento do corpo da cifra em páginas e colunas, tratando blocos de tablatura como unidades atômicas.
_Avoid_: Layout engine, renderer
