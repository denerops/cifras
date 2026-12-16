# Cifras — iOS

Cliente iOS SwiftUI que reutiliza o mesmo core (`MacCifras/`) do app macOS.
O código da UI iOS vive em `MacCifrasIOS/` e **não altera** `MacCifrasApp/`.

## Escopo atual

- Biblioteca local (SQLite) + busca
- Abrir cifra por URL, colar link ou `maccifras://open?url=...`
- Reader em scroll contínuo (1 coluna)
- Transpose, fonte, conteúdo, tablatura, auto-scroll
- Diagramas de acorde no toque
- Afinador (microfone)
- Metrônomo (BPM global, igual nos demais controles do reader)
- Compartilhar link do Safari → importa a cifra (Share Extension)
- Mini player Spotify Connect (Premium; OAuth PKCE + Web API)

Ainda não portado: Safari hotkey (macOS), modo páginas multi-coluna.

## Pré-requisitos

- Xcode completo (SDK iOS) — Command Line Tools sozinho não basta
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Build

```bash
xcodegen generate
./Scripts/build-ios.sh
```

No Xcode: abra `MacCifras.xcodeproj`, scheme **MacCifrasIOS**, rode no Simulator ou device.

O scheme **MacCifras** continua sendo o app macOS (inalterado).

## Arquitetura

| Target | Plataforma | Fontes |
|--------|------------|--------|
| `MacCifrasCore` | macOS | `MacCifras/` |
| `MacCifras` | macOS | `MacCifrasApp/` |
| `MacCifrasCoreIOS` | iOS | `MacCifras/` (mesmo código, módulo `MacCifrasCore`) |
| `MacCifrasIOS` | iOS | `MacCifrasIOS/` |
| `MacCifrasIOSShare` | iOS app extension | `MacCifrasIOSShare/` (share sheet → `maccifras://open?url=…`) |

No Safari: Compartilhar → **Cifras** (se não aparecer, toque em Editar na folha de compartilhamento e ative). O link do Cifra Club abre o app e importa como “Colar link”.

`Package.swift` permanece macOS-only — o fluxo `swift build` / `./Scripts/relaunch-app.sh` do desktop não muda.
