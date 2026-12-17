import SwiftUI

struct HelpSheetView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ajuda")
                        .font(.title2.weight(.semibold))
                    Text("Cifras — leitor de cifras do Cifra Club, sem anúncios, com biblioteca local neste Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 16)
                Button("Fechar") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)

            Divider().opacity(0.35)

            ScrollView {
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 22) {
                        shortcutSection("Abrir e navegar", rows: [
                            ("⌥Space", "Buscar músicas e artistas"),
                            ("⌘V", "Colar link do Cifra Club e abrir"),
                            ("⌥⌘C", "Abrir a aba atual do Safari"),
                            ("⌘I", "Ir para a página inicial"),
                            ("M", "Abrir ou fechar o inspector de controles (direita)"),
                            ("T", "Abrir o afinador"),
                            ("H", "Abrir esta ajuda"),
                        ])

                        shortcutSection("Como usar", rows: [
                            ("1.", "Cole um link (⌘V) ou busque na Biblioteca (lupa da toolbar ou ⌥Space)."),
                            ("2.", "Com a cifra aberta, Controles (M) abre o inspector à direita: Ensaio (tom), Tempo (metrônomo) e Leitura."),
                            ("3.", "Só o tom é lembrado por cifra. Instrumento, colunas, fonte, metrônomo e modos de exibição valem para todas."),
                            ("4.", "Os diagramas ficam à esquerda, na ordem da música. Presets Estudo / Palco ajustam diagramas e modo de uma vez."),
                            ("5.", "Navegue por páginas (↑ ↓) ou ative o modo Scroll."),
                            ("6.", "No mini player, conecte o Spotify (Premium) para tocar a faixa."),
                            ("7.", "Afinador pelo atalho T (não fica no inspector)."),
                            ("8.", "Favoritar e playlist ficam no menu ⋯ do inspector."),
                            ("9.", "Abra uma playlist e toque ▶︎ Performance para navegar próxima/anterior sem sair da cifra."),
                            ("10.", "No Spotlight (⌥Space) cole um link do Cifra Club ou busque músicas novas no site."),
                        ])
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    shortcutSection("Leitura da cifra", rows: [
                        ("↑ ↓", "Mudar de página"),
                        ("S", "Play / pause do auto-scroll (modo Scroll)"),
                        ("Space", "Play / pause no Spotify"),
                        ("← →", "Voltar / avançar 10s no Spotify"),
                        ("1 / 2 / 3", "Usar 1, 2 ou 3 colunas"),
                        ("+ / −", "Subir ou descer o tom"),
                        ("0", "Voltar ao tom original"),
                        ("⌘+ / ⌘−", "Aumentar ou diminuir o texto"),
                        ("Tab", "Ocultar ou mostrar tablaturas (todas as cifras)"),
                    ])
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(24)
            }
        }
        .frame(width: 920, height: 580)
        .background(AppTheme.canvas)
    }

    private func shortcutSection(_ title: String, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack(alignment: .top, spacing: 14) {
                        Text(row.0)
                            .font(.callout.weight(.semibold).monospaced())
                            .foregroundStyle(AppTheme.chord)
                            .frame(width: 100, alignment: .leading)
                        Text(row.1)
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)

                    if index < rows.count - 1 {
                        Divider().opacity(0.25)
                    }
                }
            }
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(0.04))
            }
        }
    }
}
