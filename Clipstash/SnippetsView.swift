import SwiftUI

struct SnippetsView: View {
    @EnvironmentObject private var library: ClipLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var snippets: [Snippet] = []
    @State private var title = ""
    @State private var bodyText = ""
    @State private var editing: Snippet?
    @State private var filling: Snippet?
    @State private var values: [String: String] = [:]

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            List {
                Section(editing == nil ? "New snippet" : "Edit snippet") {
                    TextField("Title", text: $title)
                    TextField("Body. Use {{name}}, {{date}}, {{time}}", text: $bodyText, axis: .vertical)
                    HStack {
                        Button(editing == nil ? "Save snippet" : "Save changes") {
                            save()
                        }
                        .disabled(!canSave)
                        .opacity(canSave ? 1 : 0.4)
                        if editing != nil {
                            Spacer()
                            Button("Cancel") { clearEditor() }
                        }
                    }
                }
                Section("Saved") {
                    if snippets.isEmpty {
                        Text("No snippets yet")
                            .foregroundStyle(AppTheme.muted)
                    }
                    ForEach(snippets) { snippet in
                        HStack(spacing: 8) {
                            Button {
                                values = [:]
                                filling = snippet
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(snippet.title).font(.body.weight(.semibold)).foregroundStyle(AppTheme.ink)
                                    Text(snippet.body).font(.caption).foregroundStyle(AppTheme.muted).lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            Button {
                                beginEdit(snippet)
                            } label: {
                                Image(systemName: "pencil")
                                    .foregroundStyle(Color(uiColor: library.settings.accent.uiColor))
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Edit \(snippet.title)")
                        }
                        .listRowBackground(AppTheme.card)
                        .swipeActions(edge: .leading) {
                            Button {
                                beginEdit(snippet)
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(Color(uiColor: library.settings.accent.uiColor))
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                library.deleteSnippet(id: snippet.id)
                                if editing?.id == snippet.id { clearEditor() }
                                reload()
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .readableColumn()
            .background(AppTheme.background)
            .navigationTitle("Snippets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear { reload() }
            .sheet(item: $filling) { snippet in
                SnippetFillView(snippet: snippet, values: $values) { expanded in
                    library.copyText(expanded)
                    filling = nil
                }
            }
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSave else { return }
        library.saveSnippet(title: trimmed, body: bodyText, id: editing?.id)
        clearEditor()
        reload()
    }

    private func beginEdit(_ snippet: Snippet) {
        editing = snippet
        title = snippet.title
        bodyText = snippet.body
    }

    private func clearEditor() {
        title = ""
        bodyText = ""
        editing = nil
    }

    private func reload() { snippets = library.store.snippets() }
}

private struct SnippetFillView: View {
    let snippet: Snippet
    @Binding var values: [String: String]
    var copy: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let fields = SnippetTemplate.promptFields(in: snippet.body)
        let preview = SnippetTemplate.expand(body: snippet.body, values: values, now: Date())
        return NavigationStack {
            Form {
                ForEach(fields, id: \.self) { field in
                    TextField(field, text: Binding(
                        get: { values[field] ?? "" },
                        set: { values[field] = $0 }
                    ))
                }
                Section("Preview") {
                    Text(preview)
                        .textSelection(.enabled)
                }
            }
            .scrollContentBackground(.hidden)
            .readableColumn()
            .background(AppTheme.background)
            .navigationTitle(snippet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Copy") { copy(preview) }
                }
            }
        }
    }
}
