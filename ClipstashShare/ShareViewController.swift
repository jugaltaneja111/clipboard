import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let symbolView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let doneButton = UIButton(type: .system)
    private var accent = AccentChoice.forest.uiColor

    override func viewDidLoad() {
        super.viewDidLoad()
        accent = SharedAccent.color()
        view.backgroundColor = Palette.background
        preferredContentSize = CGSize(width: 320, height: 260)
        buildLayout()
        show(symbol: "hourglass", title: "Saving…", detail: "Adding this to Clipstash.", busy: true)
        Task { @MainActor in
            await importSharedItem()
        }
    }

    private func buildLayout() {
        symbolView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 36, weight: .regular)
        symbolView.tintColor = accent
        symbolView.translatesAutoresizingMaskIntoConstraints = false

        spinner.color = accent
        spinner.hidesWhenStopped = true

        titleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = Palette.ink
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        detailLabel.font = .systemFont(ofSize: 15)
        detailLabel.textColor = Palette.muted
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 0

        doneButton.setTitle("Done", for: .normal)
        doneButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        doneButton.tintColor = accent
        doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)
        doneButton.isHidden = true
        doneButton.isEnabled = false

        let stack = UIStackView(arrangedSubviews: [spinner, symbolView, titleLabel, detailLabel, doneButton])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @MainActor
    private func importSharedItem() async {
        let collected = await collect()
        let imageJPEG = collected.image.flatMap { image -> Data? in
            if let png = image.pngData(), let jpeg = ImageTranscoder.jpegData(from: png) { return jpeg }
            return image.jpegData(compressionQuality: 0.82)
        }
        guard collected.text != nil || collected.url != nil || imageJPEG != nil else {
            show(symbol: "tray", title: "Nothing to save", detail: "Clipstash can save text, links, and pictures.")
            return
        }

        if ClipstashLibrary.location.mode == .appGroup,
           let draft = ClipContent.makeDraft(
            text: collected.text,
            url: collected.url,
            suggestedTitle: collected.title,
            imageJPEG: imageJPEG,
            source: .share
           ) {
            let outcome = ClipstashLibrary.store.capture(draft)
            switch outcome {
            case .saved, .duplicate:
                show(symbol: "checkmark.circle", title: "Saved to Clipstash", detail: "It's in your history.")
                scheduleDismiss()
            case .empty, .unchanged, .blocked:
                show(symbol: "exclamationmark.triangle", title: "Couldn't save", detail: "Open Clipstash and try again.")
            }
            return
        }

        PasteboardCapture.writeSharedItem(
            text: collected.text,
            url: collected.url,
            image: collected.image,
            store: ClipstashLibrary.store
        )
        guard let openURL = ImportURL.make(
            text: collected.text,
            title: collected.title,
            url: collected.url?.absoluteString,
            includePasteboard: true
        ) else {
            show(symbol: "arrow.up.forward.app", title: "Open Clipstash", detail: "The shared item is copied. Open Clipstash and it will save it.")
            return
        }
        show(symbol: "arrow.up.forward.app", title: "Opening Clipstash", detail: "This install keeps the keyboard list separate, so the app has to open to finish saving.")
        extensionContext?.open(openURL) { [weak self] accepted in
            DispatchQueue.main.async {
                if accepted {
                    self?.extensionContext?.completeRequest(returningItems: nil)
                } else {
                    self?.show(symbol: "arrow.up.forward.app", title: "Open Clipstash", detail: "The shared item is copied. Open the Clipstash app and it will save it.")
                }
            }
        }
    }

    private func collect() async -> (text: String?, url: URL?, image: UIImage?, title: String?) {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        var text: String?
        var url: URL?
        var image: UIImage?
        var title: String?
        for item in items {
            if title == nil {
                title = item.attributedTitle?.string
            }
            for provider in item.attachments ?? [] {
                if image == nil, provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    image = await loadImage(provider)
                }
                if url == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    url = await loadURL(provider)
                }
                if text == nil {
                    if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                        text = await loadText(provider, type: UTType.plainText.identifier)
                    } else if provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                        text = await loadText(provider, type: UTType.text.identifier)
                    }
                }
            }
            if text == nil {
                text = item.attributedContentText?.string
            }
        }
        if title == text { title = nil }
        return (text, url, image, title)
    }

    private func loadImage(_ provider: NSItemProvider) async -> UIImage? {
        guard let item = await loadItem(provider, type: UTType.image.identifier) else { return nil }
        if let image = item as? UIImage { return image }
        if let data = item as? Data { return UIImage(data: data) }
        if let url = item as? URL, let data = try? Data(contentsOf: url) { return UIImage(data: data) }
        return nil
    }

    private func loadURL(_ provider: NSItemProvider) async -> URL? {
        guard let item = await loadItem(provider, type: UTType.url.identifier) else { return nil }
        if let url = item as? URL { return url }
        if let string = item as? String { return URL(string: string) }
        if let data = item as? Data, let string = String(data: data, encoding: .utf8) { return URL(string: string) }
        return nil
    }

    private func loadText(_ provider: NSItemProvider, type: String) async -> String? {
        guard let item = await loadItem(provider, type: type) else { return nil }
        if let string = item as? String { return string }
        if let attributed = item as? NSAttributedString { return attributed.string }
        if let data = item as? Data { return String(data: data, encoding: .utf8) }
        return nil
    }

    private func loadItem(_ provider: NSItemProvider, type: String) async -> NSSecureCoding? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }

    private func show(symbol: String, title: String, detail: String, busy: Bool = false) {
        titleLabel.text = title
        detailLabel.text = detail
        if busy {
            symbolView.isHidden = true
            spinner.color = accent
            spinner.startAnimating()
            doneButton.isHidden = true
            doneButton.isEnabled = false
        } else {
            spinner.stopAnimating()
            symbolView.isHidden = false
            symbolView.image = UIImage(systemName: symbol)
            symbolView.tintColor = accent
            doneButton.isHidden = false
            doneButton.isEnabled = true
        }
    }

    private func scheduleDismiss() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    @objc private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}

enum SharedAccent {
    static func color() -> UIColor {
        let directory = ClipstashLibrary.store.directory
        let suite = ClipstashLibrary.location.groupID
        var settings = AppSettings.load(from: directory, suite: suite)
        if let group = KeychainVault.sharedGroup(),
           let remote = KeychainVault.loadSettings(group: group),
           remote.updatedAt > settings.updatedAt {
            settings = remote
        }
        return settings.accent.uiColor
    }
}
