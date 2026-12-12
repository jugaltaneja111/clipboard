import UIKit

@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController, UITableViewDataSource, UITableViewDelegate {
    private let header = UIStackView()
    private let globeButton = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let pinButton = UIButton(type: .system)
    private let searchButton = UIButton(type: .system)
    private let queryLabel = UILabel()
    private let backspaceButton = UIButton(type: .system)
    private let clearButton = UIButton(type: .system)
    private let queryRow = UIStackView()
    private let keysScroll = UIScrollView()
    private let keysRow = UIStackView()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private let accessLabel = UILabel()
    private let imageToast = UILabel()
    private var imageToastTimer: Timer?

    private var clips: [ClipRecord] = []
    private var query = ""
    private var searching = false
    private var pinnedOnly = false
    private var queryHeight: NSLayoutConstraint?
    private var keysHeight: NSLayoutConstraint?
    private var settings = AppSettings()
    private var lastDocumentSpace: Date?
    private let spaceButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        settings = AppSettings.load(from: ClipstashLibrary.store.directory)
        view.backgroundColor = Palette.background
        let height = view.heightAnchor.constraint(equalToConstant: 292)
        height.priority = UILayoutPriority(750)
        height.isActive = true
        buildHeader()
        buildSearch()
        buildTable()
        buildImageToast()
        layoutChrome()
        updateSearchVisibility()
        applyChrome()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasFullAccess {
            let primed = ClipSync.synchronize(
                store: ClipstashLibrary.store,
                appGroupID: ClipstashLibrary.location.groupID
            )
            settings = primed.settings
            if settings.keyboardAutoSave {
                _ = PasteboardCapture.captureCurrent(source: .keyboard)
            }
        } else {
            settings = AppSettings.load(from: ClipstashLibrary.store.directory)
        }
        let status = ClipSync.synchronize(
            store: ClipstashLibrary.store,
            appGroupID: ClipstashLibrary.location.groupID
        )
        settings = status.settings
        applyChrome()
        reloadList()
    }

    private func buildHeader() {
        globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        globeButton.tintColor = Palette.forest
        globeButton.accessibilityLabel = "Next keyboard"
        globeButton.addTarget(self, action: #selector(nextKeyboard), for: .touchUpInside)
        globeButton.widthAnchor.constraint(equalToConstant: 44).isActive = true

        titleLabel.text = "Clipstash"
        titleLabel.font = .systemFont(ofSize: 17, weight: .bold)
        titleLabel.textColor = Palette.ink
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        spaceButton.setTitle("space", for: .normal)
        spaceButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        spaceButton.accessibilityLabel = "Space"
        spaceButton.addTarget(self, action: #selector(insertSpace), for: .touchUpInside)
        spaceButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true

        pinButton.setImage(UIImage(systemName: "pin"), for: .normal)
        pinButton.tintColor = Palette.copper
        pinButton.accessibilityLabel = "Show pinned"
        pinButton.addTarget(self, action: #selector(togglePinned), for: .touchUpInside)
        pinButton.widthAnchor.constraint(equalToConstant: 44).isActive = true

        searchButton.setImage(UIImage(systemName: "magnifyingglass"), for: .normal)
        searchButton.tintColor = Palette.forest
        searchButton.accessibilityLabel = "Search"
        searchButton.addTarget(self, action: #selector(toggleSearch), for: .touchUpInside)
        searchButton.widthAnchor.constraint(equalToConstant: 44).isActive = true

        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 4
        header.addArrangedSubview(globeButton)
        header.addArrangedSubview(titleLabel)
        header.addArrangedSubview(spaceButton)
        header.addArrangedSubview(pinButton)
        header.addArrangedSubview(searchButton)
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)
    }

    private func buildSearch() {
        queryLabel.font = .systemFont(ofSize: 15, weight: .medium)
        queryLabel.textColor = Palette.ink
        queryLabel.text = "Search"
        backspaceButton.setImage(UIImage(systemName: "delete.left"), for: .normal)
        backspaceButton.tintColor = Palette.ink
        backspaceButton.accessibilityLabel = "Delete letter"
        backspaceButton.addTarget(self, action: #selector(deleteLetter), for: .touchUpInside)
        clearButton.setTitle("Clear", for: .normal)
        clearButton.tintColor = Palette.copper
        clearButton.addTarget(self, action: #selector(clearQuery), for: .touchUpInside)
        queryRow.axis = .horizontal
        queryRow.spacing = 8
        queryRow.alignment = .center
        queryRow.addArrangedSubview(queryLabel)
        queryRow.addArrangedSubview(backspaceButton)
        queryRow.addArrangedSubview(clearButton)
        queryRow.translatesAutoresizingMaskIntoConstraints = false
        queryRow.layoutMargins = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        queryRow.isLayoutMarginsRelativeArrangement = true
        view.addSubview(queryRow)

        keysRow.axis = .horizontal
        keysRow.spacing = 6
        let characters = Array("1234567890abcdefghijklmnopqrstuvwxyz ")
        for character in characters {
            let button = UIButton(type: .system)
            let label = character == " " ? "space" : String(character)
            var config = UIButton.Configuration.plain()
            config.title = label
            config.baseForegroundColor = Palette.ink
            config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
            config.background.backgroundColor = Palette.card
            config.background.cornerRadius = 6
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                outgoing.font = .systemFont(ofSize: 16, weight: .semibold)
                return outgoing
            }
            button.configuration = config
            button.accessibilityLabel = character == " " ? "Space" : String(character)
            button.addAction(UIAction { [weak self] _ in
                self?.append(character == " " ? " " : String(character))
            }, for: .touchUpInside)
            keysRow.addArrangedSubview(button)
        }
        keysRow.translatesAutoresizingMaskIntoConstraints = false
        keysScroll.addSubview(keysRow)
        keysScroll.translatesAutoresizingMaskIntoConstraints = false
        keysScroll.showsHorizontalScrollIndicator = false
        view.addSubview(keysScroll)
        NSLayoutConstraint.activate([
            keysRow.leadingAnchor.constraint(equalTo: keysScroll.contentLayoutGuide.leadingAnchor, constant: 12),
            keysRow.trailingAnchor.constraint(equalTo: keysScroll.contentLayoutGuide.trailingAnchor, constant: -12),
            keysRow.topAnchor.constraint(equalTo: keysScroll.contentLayoutGuide.topAnchor),
            keysRow.bottomAnchor.constraint(equalTo: keysScroll.contentLayoutGuide.bottomAnchor),
            keysRow.heightAnchor.constraint(equalTo: keysScroll.frameLayoutGuide.heightAnchor)
        ])
    }

    private func buildTable() {
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(KeyboardClipCell.self, forCellReuseIdentifier: KeyboardClipCell.reuseID)
        tableView.backgroundColor = .clear
        tableView.separatorColor = Palette.line
        tableView.rowHeight = 62
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.font = .systemFont(ofSize: 15)
        emptyLabel.textColor = Palette.muted
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        accessLabel.text = "Clipstash needs Full Access to read what you copied and to show your saved clips.\n\nSettings → General → Keyboard → Keyboards → Clipstash → Allow Full Access."
        accessLabel.numberOfLines = 0
        accessLabel.textAlignment = .center
        accessLabel.font = .systemFont(ofSize: 14)
        accessLabel.textColor = Palette.ink
        accessLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(accessLabel)
    }

    private func layoutChrome() {
        let queryHeight = queryRow.heightAnchor.constraint(equalToConstant: 0)
        let keysHeight = keysScroll.heightAnchor.constraint(equalToConstant: 0)
        self.queryHeight = queryHeight
        self.keysHeight = keysHeight
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            header.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
            header.heightAnchor.constraint(equalToConstant: 44),

            queryRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            queryRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            queryRow.topAnchor.constraint(equalTo: header.bottomAnchor),
            queryHeight,

            keysScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keysScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keysScroll.topAnchor.constraint(equalTo: queryRow.bottomAnchor),
            keysHeight,

            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: keysScroll.bottomAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),

            accessLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            accessLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            accessLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),

            imageToast.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            imageToast.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 16),
            imageToast.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
            imageToast.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10)
        ])
    }

    private func buildImageToast() {
        imageToast.font = .systemFont(ofSize: 13, weight: .semibold)
        imageToast.textColor = Palette.ink
        imageToast.textAlignment = .center
        imageToast.numberOfLines = 2
        imageToast.backgroundColor = Palette.card
        imageToast.layer.cornerRadius = 14
        imageToast.clipsToBounds = true
        imageToast.isHidden = true
        imageToast.isUserInteractionEnabled = false
        imageToast.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageToast)
    }

    private func showImageToast(_ text: String) {
        imageToast.text = "  \(text)  "
        imageToast.isHidden = false
        view.bringSubviewToFront(imageToast)
        imageToastTimer?.invalidate()
        imageToastTimer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: false) { [weak self] _ in
            self?.imageToast.isHidden = true
        }
    }

    private func updateSearchVisibility() {
        queryHeight?.constant = searching ? 32 : 0
        keysHeight?.constant = searching ? 40 : 0
        queryRow.isHidden = !searching
        keysScroll.isHidden = !searching
        searchButton.tintColor = searching ? Palette.copper : Palette.forest
        updateQueryLabel()
    }

    private func updateQueryLabel() {
        queryLabel.text = query.isEmpty ? "Type to search" : query
        queryLabel.textColor = query.isEmpty ? Palette.muted : Palette.ink
    }

    private func reloadList() {
        let allowed = hasFullAccess
        accessLabel.isHidden = allowed
        tableView.isHidden = !allowed
        emptyLabel.isHidden = true
        pinButton.isEnabled = allowed
        searchButton.isEnabled = allowed
        guard allowed else {
            clips = []
            tableView.reloadData()
            return
        }
        clips = ClipstashLibrary.store.fetchForKeyboard(query: query, limit: 250)
        if pinnedOnly {
            clips = clips.filter(\.isPinned)
        }
        tableView.reloadData()
        emptyLabel.isHidden = !clips.isEmpty
        emptyLabel.text = query.isEmpty
            ? "Nothing here yet. Copy something, then open this keyboard again."
            : "No clips match."
    }

    @objc private func nextKeyboard() {
        advanceToNextInputMode()
    }

    @objc private func toggleSearch() {
        searching.toggle()
        updateSearchVisibility()
        view.layoutIfNeeded()
    }

    @objc private func togglePinned() {
        pinnedOnly.toggle()
        pinButton.setImage(UIImage(systemName: pinnedOnly ? "pin.fill" : "pin"), for: .normal)
        pinButton.accessibilityLabel = pinnedOnly ? "Show all clips" : "Show pinned"
        reloadList()
    }

    @objc private func deleteLetter() {
        guard !query.isEmpty else { return }
        query.removeLast()
        updateQueryLabel()
        reloadList()
    }

    @objc private func clearQuery() {
        query = ""
        updateQueryLabel()
        reloadList()
    }

    private func append(_ text: String) {
        query.append(text)
        updateQueryLabel()
        reloadList()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        clips.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: KeyboardClipCell.reuseID, for: indexPath) as! KeyboardClipCell
        cell.configure(clips[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let clip = clips[indexPath.row]
        let wantsImage = clip.category == .image || clip.pasteText == nil
        if wantsImage {
            guard let url = ClipstashLibrary.store.imageURL(for: clip),
                  let data = try? Data(contentsOf: url),
                  let image = UIImage(data: data) else {
                showImageToast("Couldn't copy that image.")
                return
            }
            PasteboardCapture.writeImage(image, hash: clip.contentHash, store: ClipstashLibrary.store)
            showImageToast("Image copied. Tap Paste to insert.")
            return
        }
        if let text = clip.pasteText {
            let before = textDocumentProxy.documentContextBeforeInput
            let output = ClipInsert.spaced(text, before: before, enabled: settings.smartSpacing)
            textDocumentProxy.insertText(output)
            lastDocumentSpace = nil
            tapFeedback()
        }
    }

    @objc private func insertSpace() {
        let now = Date()
        if settings.doubleSpacePeriod,
           let last = lastDocumentSpace,
           now.timeIntervalSince(last) < 0.45 {
            textDocumentProxy.deleteBackward()
            textDocumentProxy.insertText(". ")
            lastDocumentSpace = nil
        } else {
            textDocumentProxy.insertText(" ")
            lastDocumentSpace = now
        }
        tapFeedback()
    }

    private func applyChrome() {
        overrideUserInterfaceStyle = settings.theme.interfaceStyle
        let accent = settings.accent.uiColor
        view.tintColor = accent
        globeButton.tintColor = accent
        searchButton.tintColor = searching ? Palette.copper : accent
        spaceButton.tintColor = Palette.ink
        view.backgroundColor = Palette.background
    }

    private func tapFeedback() {
        guard settings.haptics else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

private final class KeyboardClipCell: UITableViewCell {
    static let reuseID = "clip"
    private let iconBackground = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let pinView = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectedBackgroundView = UIView()
        selectedBackgroundView?.backgroundColor = Palette.line

        iconBackground.layer.cornerRadius = 8
        iconBackground.translatesAutoresizingMaskIntoConstraints = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconBackground.addSubview(iconView)

        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = Palette.ink
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = Palette.muted
        let labels = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        labels.axis = .vertical
        labels.spacing = 2
        labels.translatesAutoresizingMaskIntoConstraints = false

        pinView.image = UIImage(systemName: "pin.fill")
        pinView.tintColor = Palette.copper
        pinView.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(iconBackground)
        contentView.addSubview(labels)
        contentView.addSubview(pinView)
        NSLayoutConstraint.activate([
            iconBackground.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            iconBackground.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconBackground.widthAnchor.constraint(equalToConstant: 34),
            iconBackground.heightAnchor.constraint(equalToConstant: 34),
            iconView.centerXAnchor.constraint(equalTo: iconBackground.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBackground.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),
            labels.leadingAnchor.constraint(equalTo: iconBackground.trailingAnchor, constant: 10),
            labels.trailingAnchor.constraint(lessThanOrEqualTo: pinView.leadingAnchor, constant: -8),
            labels.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            pinView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            pinView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            pinView.widthAnchor.constraint(equalToConstant: 14)
        ])
    }

    required init?(coder: NSCoder) { return nil }

    func configure(_ clip: ClipRecord) {
        titleLabel.text = clip.displayTitle
        let subtitle = clip.subtitle
        detailLabel.text = subtitle
        detailLabel.isHidden = subtitle.isEmpty
        let tint = Palette.tint(for: clip.category)
        iconBackground.backgroundColor = tint.withAlphaComponent(0.16)
        iconView.tintColor = tint
        iconView.image = UIImage(systemName: clip.category.symbolName)
        pinView.isHidden = !clip.isPinned
        accessibilityLabel = "\(clip.category.label), \(clip.displayTitle)"
    }
}
