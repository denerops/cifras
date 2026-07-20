# Build e rebuild — Mac Cifras

O app é um produto SwiftPM. O bundle `.app` fica em `.build/<config>/MacCifras.app`.

## Pré-requisitos

- macOS com Swift toolchain (`swift --version`)
- Scripts em `Scripts/` (já no repo)

## Comandos

### Relançar (recomendado no dia a dia)

Mata qualquer instância, rebuilda, empacota e abre **uma** janela:

```bash
./Scripts/relaunch-app.sh debug
```

Release (rebuild + empacota + abre):

```bash
./Scripts/relaunch-app.sh release
```

### Build de release (só gerar o `.app`)

```bash
./Scripts/build-release.sh
```

Gera `.build/release/MacCifras.app` sem abrir o app.

### Só buildar

```bash
swift build -c debug --product MacCifras
# ou
swift build -c release --product MacCifras
```

### Empacotar o `.app` (sem abrir)

```bash
./Scripts/package-app.sh debug
open .build/debug/MacCifras.app   # opcional
```

### Testes

```bash
swift test
```

## Onde fica o app

| Config  | Bundle                                      |
|---------|---------------------------------------------|
| debug   | `.build/debug/MacCifras.app`                |
| release | `.build/release/MacCifras.app`              |

## Fluxo do agente (Cursor)

Depois de mudar código do app (`MacCifras/`, `MacCifrasApp/`), o agente deve rodar:

```bash
./Scripts/relaunch-app.sh debug
```

Assim você não precisa rebuildar na mão para ver a mudança.
