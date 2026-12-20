# Build e rebuild — Cifras

O Mac é um produto SwiftPM. O bundle fica em `.build/<config>/MacCifras.app`.

O iPhone usa o `MacCifras.xcodeproj` gerado pelo XcodeGen. O núcleo compartilhado é a pasta `MacCifras/` (módulo `MacCifrasCore` no Mac, `MacCifrasCoreIOS` no iPhone). A interface de cada um fica em `MacCifrasApp/` e `MacCifrasIOS/`.

## Pré-requisitos

- macOS com Swift (`swift --version`)
- Para o iPhone: Xcode completo (o Command Line Tools sozinho não traz o SDK iOS) e [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- iPhone de desenvolvimento desbloqueado, com o cabo ou a rede local, Developer Mode e confiança neste Mac

## Mac

Mata a instância antiga, rebuilda, empacota e abre uma janela:

```bash
./Scripts/relaunch-app.sh debug
```

Release (rebuild, empacota e abre):

```bash
./Scripts/relaunch-app.sh release
```

Só gerar o `.app` de release, sem abrir:

```bash
./Scripts/build-release.sh
```

Só compilar:

```bash
swift build -c debug --product MacCifras
swift build -c release --product MacCifras
```

Empacotar sem abrir:

```bash
./Scripts/package-app.sh debug
open .build/debug/MacCifras.app
```

| Config  | Bundle                         |
|---------|--------------------------------|
| debug   | `.build/debug/MacCifras.app`   |
| release | `.build/release/MacCifras.app` |

## iPhone

`./Scripts/relaunch-ios.sh` roda o XcodeGen, compila para `iphoneos` e instala no iPhone **Dener** (`IOS_DEVICE_UDID`, padrão `00008140-000475D40A22801C`). Não usa o Simulator. Se o aparelho estiver bloqueado ou ausente, o script para.

```bash
./Scripts/relaunch-ios.sh
```

Bundle: `br.com.maccifras.ios`. O derived data fica em `.derivedData-ios/`.

No Xcode: abra `MacCifras.xcodeproj`, scheme **MacCifrasIOS**. O scheme **MacCifras** é o app de mesa.

Compilar sem instalar:

```bash
xcodegen generate
./Scripts/build-ios.sh
```

## Dump do Cifra Club (`CifraDump`)

Baixa em lote as cifras que faltam para a biblioteca do Mac, reusando o cliente, o parser e o banco do app (`MacCifrasCore`). Feito para rodar com calma: uma requisição por vez, intervalo mínimo entre elas (`--delay-ms`, padrão 1000), backoff em 429/503 e parada imediata em 403. O progresso é o próprio banco — rodar de novo continua de onde parou. Feche o app antes; a ferramenta faz backup do banco em `~/Library/Application Support/MacCifras/backups/` antes da primeira escrita.

```bash
swift build -c release --product CifraDump
.build/release/CifraDump status
.build/release/CifraDump trending --pages 2
.build/release/CifraDump sync-all
.build/release/CifraDump dump raul-seixas gabriel-guedes --delay-ms 1000
.build/release/CifraDump dump-trending --artists 3 --delay-ms 1000
```

Comandos: `status` (pendências por artista, sem rede), `trending` (artistas "em alta" do Explorar), `sync <slug...>` / `sync-all` (catálogo completo — `/{slug}/musicas.html` é só a primeira página de 50; o resto vem de `/explorar/musicas/?artist=<id>&page=N`), `dump <slug...>` (sincroniza e baixa o que falta, mais tocadas primeiro; `--limit N` por artista) e `dump-trending --artists N` (os N primeiros em alta que ainda não estão na biblioteca).

Depois do dump, a biblioteca web é regerada do banco:

```bash
python3 web/scripts/export_library.py
```

## Testes

```bash
swift test
```

Os testes são XCTest no target `MacCifrasTests` e cobrem o núcleo (parser, store, metrônomo, afinação, transpose). A interface iOS só compila pelo `xcodebuild`.

## O que o agente deve rodar

Depois de mudar Swift em `MacCifras/`, `MacCifrasApp/`, `project.yml` ou o empacotamento do Mac:

```bash
./Scripts/relaunch-app.sh debug
```

Depois de mudar `MacCifrasIOS/`, o `project.yml` do iOS, entitlements ou `Info.plist` do iPhone:

```bash
./Scripts/relaunch-ios.sh
```

Um arquivo novo em `MacCifras/` entra no pacote Swift e no framework iOS. `xcodegen generate`, dentro do relaunch do iPhone, reescreve o `project.pbxproj`.
