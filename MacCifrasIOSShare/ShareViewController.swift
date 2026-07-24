import UIKit
import UniformTypeIdentifiers

/// Appears in the system share sheet (Safari, etc.). Forwards a Cifra Club URL into the main app
/// via `maccifras://open?url=…`, which uses the same import path as paste/open.
final class ShareViewController: UIViewController {
    private let spinner = UIActivityIndicatorView(style: .large)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = .white
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        spinner.startAnimating()

        Task { await processSharedItems() }
    }

    private func processSharedItems() async {
        let raw = await extractSharedURLString()
        guard let raw, let deepLink = Self.deepLink(forSharedURLString: raw) else {
            await MainActor.run {
                finishWithMessage("Compartilhe um link do Cifra Club.")
            }
            return
        }

        await MainActor.run {
            openContainingApp(deepLink)
            // Give the open request a beat before tearing down the extension.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            }
        }
    }

    private func extractSharedURLString() async -> String? {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else { return nil }

        for item in items {
            guard let attachments = item.attachments else { continue }
            for provider in attachments {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let value = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier)
                {
                    if let url = value as? URL {
                        return url.absoluteString
                    }
                    if let url = value as? NSURL {
                        return url.absoluteString
                    }
                }

                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let value = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier),
                   let text = value as? String
                {
                    if let url = Self.firstHTTPURL(in: text) {
                        return url
                    }
                }
            }
        }
        return nil
    }

    private static func deepLink(forSharedURLString raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let shared = URL(string: trimmed),
              IncomingURLParser.cifraURLString(from: shared) != nil
        else {
            return nil
        }
        return makeOpenURL(trimmed)
    }

    private static func makeOpenURL(_ cifraURL: String) -> URL? {
        var components = URLComponents()
        components.scheme = "maccifras"
        components.host = "open"
        components.queryItems = [URLQueryItem(name: "url", value: cifraURL)]
        return components.url
    }

    private static func firstHTTPURL(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https"
        {
            return trimmed
        }

        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        let match = detector.firstMatch(in: trimmed, options: [], range: range)
        guard let match, let url = match.url else { return nil }
        return url.absoluteString
    }

    private func openContainingApp(_ url: URL) {
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:], completionHandler: nil)
                return
            }
            responder = current.next
        }
        // Best-effort fallback (may no-op for share extensions).
        extensionContext?.open(url, completionHandler: nil)
    }

    private func finishWithMessage(_ message: String) {
        let alert = UIAlertController(title: "Mac Cifras", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
        })
        present(alert, animated: true)
    }
}
