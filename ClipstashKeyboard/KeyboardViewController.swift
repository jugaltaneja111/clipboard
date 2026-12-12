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
    private let keysPanel = UIStackView()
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
    private var symbolsMode = false
    private var showingSnippets = false
    private var keyboardHeight: NSLayoutConstraint?
    private var queueHeight: NSLayoutConstraint?
    private let queueBanner = UIStackView()
    private let queueLabel = UILabel()
    private var snippetRows: [Snippet] = []
    private var fillingSnippet: Snippet?
    private var fillFields: [String] = []
    private var fillIndex = 0
    private var fillValues: [String: String] = [:]
    private var snippetPreviewing = false
    private let spaceButton = UIButton(type: .system)
    private let snippetsButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        settings = AppSettings.load(from: ClipstashLibrary.store.directory)
        view.backgroundColor = Palette.background
        let height = view.heightAnchor.constraint(equalToConstant: 292)
        height.priority = UILayoutPriority(750)
        height.isActive = true
        keyboardHeight = height
        buildHeader()
        buildSearch()
        buildTable()
        buildImageToast()
        layoutChrome()
        updateSearchVisibility()
        applyChrome()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection?.verticalSizeClass != traitCollection.verticalSizeClass else { return }
        updateSearchVisibility()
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
        refreshQueueBanner()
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

        snippetsButton.setImage(UIImage(systemName: "text.badge.plus"), for: .normal)
        snippetsButton.tintColor = Palette.forest
        snippetsButton.accessibilityLabel = "Snippets"
        snippetsButton.addTarget(self, action: #selector(toggleSnippets), for: .touchUpInside)
        snippetsButton.widthAnchor.constraint(equalToConstant: 44).isActive = true

        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 4
        header.addArrangedSubview(globeButton)
        header.addArrangedSubview(titleLabel)
        header.addArrangedSubview(spaceButton)
        header.addArrangedSubview(pinButton)
        header.addArrangedSubview(searchButton)
        header.addArrangedSubview(snippetsButton)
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

        keysPanel.axis = .vertical
        keysPanel.spacing = 4
        keysPanel.translatesAutoresizingMaskIntoConstraints = false
        keysPanel.isLayoutMarginsRelativeArrangement = true
        keysPanel.layoutMargins = UIEdgeInsets(top: 4, left: 6, bottom: 4, right: 6)
        view.addSubview(keysPanel)
        rebuildKeys()

        queueLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        queueLabel.textColor = Palette.ink
        queueLabel.numberOfLines = 2
        queueBanner.axis = .vertical
        queueBanner.spacing = 2
        queueBanner.isHidden = true
        queueBanner.translatesAutoresizingMaskIntoConstraints = false
        queueBanner.addArrangedSubview(queueLabel)
        let queueButtons = UIStackView()
        queueButtons.axis = .horizontal
        queueButtons.distribution = .fillEqually
        for item in [("Previous", #selector(queuePrevious)), ("Insert", #selector(queueInsert)), ("Skip", #selector(queueSkip)), ("End", #selector(queueEnd))] {
            let button = UIButton(type: .system)
            button.setTitle(item.0, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
            button.addTarget(self, action: item.1, for: .touchUpInside)
            queueButtons.addArrangedSubview(button)
        }
        queueBanner.addArrangedSubview(queueButtons)
        view.addSubview(queueBanner)
    }

    private func rebuildKeys() {
        keysPanel.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let rows: [[String]] = symbolsMode
            ? [["1","2","3","4","5","6","7","8","9","0"], ["-","/",":",";","(",")","$","&","@"], [".",",","?","!","'","\""]]
            : [["q","w","e","r","t","y","u","i","o","p"], ["a","s","d","f","g","h","j","k","l"], ["z","x","c","v","b","n","m"]]
        for labels in rows {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 4
            row.distribution = .fillEqually
            for label in labels {
                row.addArrangedSubview(keyButton(label) { [weak self] in self?.append(label) })
            }
            keysPanel.addArrangedSubview(row)
        }
        let bottom = UIStackView()
        bottom.axis = .horizontal
        bottom.spacing = 4
        bottom.distribution = .fillProportionally
        bottom.addArrangedSubview(keyButton(symbolsMode ? "ABC" : "123") { [weak self] in
            self?.symbolsMode.toggle()
            self?.rebuildKeys()
        })
        bottom.addArrangedSubview(keyButton("space") { [weak self] in self?.append(" ") })
        bottom.addArrangedSubview(keyButton("⌫") { [weak self] in self?.deleteLetter() })
        bottom.addArrangedSubview(keyButton("Clear") { [weak self] in self?.clearQuery() })
        bottom.addArrangedSubview(keyButton(fillingSnippet == nil ? "Cancel" : (snippetPreviewing ? "Insert" : "Next")) { [weak self] in
            self?.advanceSnippetOrCancel()
        })
        keysPanel.addArrangedSubview(bottom)
    }

    private func keyButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        var config = UIButton.Configuration.plain()
        config.title = title
        config.baseForegroundColor = Palette.ink
        config.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 2)
        config.background.backgroundColor = Palette.card
        config.background.cornerRadius = 6
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 15, weight: .semibold)
            return outgoing
        }
        button.configuration = config
        button.configurationUpdateHandler = { button in
            var updated = button.configuration
            updated?.background.backgroundColor = button.isHighlighted ? Palette.line : Palette.card
            button.configuration = updated
        }
        button.heightAnchor.constraint(equalToConstant: usesCompactKeyboard ? 28 : 44).isActive = true
        button.addAction(UIAction { [weak self] _ in
            self?.tapFeedback()
            action()
        }, for: .touchUpInside)
        return button
    }

    @objc private func cancelSearch() {
        searching = false
        showingSnippets = false
        query = ""
        updateSearchVisibility()
        reloadList()
    }

    @objc private func toggleSnippets() {
        showingSnippets.toggle()
        searching = false
        updateSearchVisibility()
        reloadList()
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
        let keysHeight = keysPanel.heightAnchor.constraint(equalToConstant: 0)
        self.queryHeight = queryHeight
        self.keysHeight = keysHeight
        let queueHeight = queueBanner.heightAnchor.constraint(equalToConstant: 0)
        self.queueHeight = queueHeight
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            header.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
            header.heightAnchor.constraint(equalToConstant: 36),

            queueBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            queueBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            queueBanner.topAnchor.constraint(equalTo: header.bottomAnchor),
            queueHeight,

            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: queueBanner.bottomAnchor),
            tableView.bottomAnchor.constraint(equalTo: queryRow.topAnchor),

            queryRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            queryRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            queryRow.bottomAnchor.constraint(equalTo: keysPanel.topAnchor),
            queryHeight,

            keysPanel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keysPanel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keysPanel.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            keysHeight,

            emptyLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),

            accessLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            accessLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            accessLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),

            imageToast.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            imageToast.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 16),
            imageToast.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
            imageToast.bottomAnchor.constraint(equalTo: queryRow.topAnchor, constant: -6)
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
        let typing = searching
        let compact = usesCompactKeyboard
        queryHeight?.constant = typing ? 28 : 0
        keysHeight?.constant = typing ? (compact ? 132 : 196) : 0
        queryRow.isHidden = !typing
        keysPanel.isHidden = !typing
        spaceButton.isHidden = typing
        searchButton.tintColor = searching ? Palette.copper : settings.accent.uiColor
        keyboardHeight?.constant = compact ? 230 : (typing ? 418 : 300)
        if typing { rebuildKeys() }
        updateQueryLabel()
        refreshQueueBanner()
    }

    private func refreshQueueBanner() {
        let queue = ClipstashLibrary.store.loadQueue()
        let available = Set(ClipstashLibrary.store.fetch(filter: .all, query: "").map(\.id))
        guard queue.isActive else {
            queueBanner.isHidden = true
            queueHeight?.constant = 0
            return
        }
        let progress = queue.progress(available: available)
        let name = queue.currentID(available: available).flatMap { id in
            ClipstashLibrary.store.fetch(filter: .all, query: "").first { $0.id == id }?.displayTitle
        } ?? "That clip was deleted"
        queueBanner.isHidden = false
        queueHeight?.constant = 52
        queueLabel.text = "\(progress.current) of \(progress.total)  \(name)"
    }

    @objc private func queuePrevious() {
        let available = Set(ClipstashLibrary.store.fetch(filter: .all, query: "").map(\.id))
        ClipstashLibrary.store.saveQueue(ClipstashLibrary.store.loadQueue().previous(available: available))
        refreshQueueBanner()
    }

    @objc private func queueInsert() {
        let queue = ClipstashLibrary.store.loadQueue()
        let clips = ClipstashLibrary.store.fetch(filter: .all, query: "")
        let available = Set(clips.map(\.id))
        if let id = queue.currentID(available: available), let clip = clips.first(where: { $0.id == id }), let text = clip.pasteText {
            let before = textDocumentProxy.documentContextBeforeInput
            textDocumentProxy.insertText(ClipInsert.spaced(text, before: before, enabled: settings.smartSpacing))
        }
        ClipstashLibrary.store.saveQueue(queue.inserting(available: available))
        refreshQueueBanner()
        reloadList()
    }

    @objc private func queueSkip() {
        let available = Set(ClipstashLibrary.store.fetch(filter: .all, query: "").map(\.id))
        ClipstashLibrary.store.saveQueue(ClipstashLibrary.store.loadQueue().skipping(available: available))
        refreshQueueBanner()
    }

    @objc private func queueEnd() {
        ClipstashLibrary.store.saveQueue(.idle)
        refreshQueueBanner()
    }

    private func beginSnippet(_ snippet: Snippet) {
        fillFields = SnippetTemplate.promptFields(in: snippet.body)
        fillValues = [:]
        fillIndex = 0
        fillingSnippet = snippet
        snippetPreviewing = fillFields.isEmpty
        searching = true
        showingSnippets = false
        query = ""
        queryLabel.text = snippetPreviewing
            ? SnippetTemplate.expand(body: snippet.body, values: [:], now: Date())
            : fillFields[0]
        updateSearchVisibility()
        reloadList()
    }

    private func advanceSnippetOrCancel() {
        guard let snippet = fillingSnippet else {
            cancelSearch()
            return
        }
        if snippetPreviewing {
            textDocumentProxy.insertText(SnippetTemplate.expand(body: snippet.body, values: fillValues, now: Date()))
            fillingSnippet = nil
            snippetPreviewing = false
            searching = false
            query = ""
            updateSearchVisibility()
            reloadList()
            return
        }
        if fillFields.indices.contains(fillIndex) {
            fillValues[fillFields[fillIndex]] = query
        }
        query = ""
        fillIndex += 1
        if fillIndex >= fillFields.count {
            snippetPreviewing = true
            rebuildKeys()
        }
        updateQueryLabel()
    }

    private var usesCompactKeyboard: Bool {
        traitCollection.verticalSizeClass == .compact
    }

    private func updateQueryLabel() {
        if let snippet = fillingSnippet {
            if snippetPreviewing {
                queryLabel.text = SnippetTemplate.expand(body: snippet.body, values: fillValues, now: Date())
                queryLabel.textColor = Palette.ink
                return
            }
            if fillFields.indices.contains(fillIndex) {
                queryLabel.text = query.isEmpty ? fillFields[fillIndex] : query
                queryLabel.textColor = query.isEmpty ? Palette.muted : Palette.ink
                return
            }
        }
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
        if showingSnippets {
            clips = []
            snippetRows = ClipstashLibrary.store.snippets()
            tableView.reloadData()
            emptyLabel.isHidden = !snippetRows.isEmpty
            emptyLabel.text = "No snippets yet. Add them in the Clipstash app."
            return
        }
        snippetRows = []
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
        showingSnippets ? snippetRows.count : clips.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: KeyboardClipCell.reuseID, for: indexPath) as! KeyboardClipCell
        if showingSnippets {
            let snippet = snippetRows[indexPath.row]
            cell.configureSnippet(title: snippet.title, detail: snippet.body)
        } else {
            cell.configure(clips[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if showingSnippets {
            beginSnippet(snippetRows[indexPath.row])
            return
        }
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
        snippetsButton.tintColor = accent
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
    private let timeLabel = UILabel()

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
        pinView.setContentHuggingPriority(.required, for: .horizontal)

        timeLabel.font = .systemFont(ofSize: 11)
        timeLabel.textColor = Palette.muted
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let meta = UIStackView(arrangedSubviews: [pinView, timeLabel])
        meta.axis = .horizontal
        meta.alignment = .center
        meta.spacing = 6
        meta.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(iconBackground)
        contentView.addSubview(labels)
        contentView.addSubview(meta)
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
            labels.trailingAnchor.constraint(lessThanOrEqualTo: meta.leadingAnchor, constant: -8),
            labels.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            meta.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            meta.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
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
        timeLabel.isHidden = false
        timeLabel.text = ClipTime.short(clip.createdAt)
        accessibilityLabel = "\(clip.category.label), \(clip.displayTitle), \(ClipTime.short(clip.createdAt))"
    }

    func configureSnippet(title: String, detail: String) {
        titleLabel.text = title
        detailLabel.text = detail
        detailLabel.isHidden = detail.isEmpty
        iconBackground.backgroundColor = Palette.forest.withAlphaComponent(0.16)
        iconView.tintColor = Palette.forest
        iconView.image = UIImage(systemName: "text.badge.plus")
        pinView.isHidden = true
        timeLabel.isHidden = true
        accessibilityLabel = "Snippet, \(title)"
    }
}
