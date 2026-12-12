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

    var body: some View {
        NavigationStack {
            List {
                Section("New snippet") {
                    TextField("Title", text: $title)
                    TextField("Body. Use {{name}}, {{date}}, {{time}}", text: $bodyText, axis: .vertical)
                    Button("Save snippet") {
                        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        library.saveSnippet(title: trimmed, body: bodyText, id: editing?.id)
                        title = ""
                        bodyText = ""
                        editing = nil
                        reload()
                    }
                }
                Section("Saved") {
                    if snippets.isEmpty {
                        Text("No snippets yet")
                            .foregroundStyle(AppTheme.muted)
                    }
                    ForEach(snippets) { snippet in
                        Button {
                            values = [:]
                            filling = snippet
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(snippet.title).font(.body.weight(.semibold)).foregroundStyle(AppTheme.ink)
                                Text(snippet.body).font(.caption).foregroundStyle(AppTheme.muted).lineLimit(2)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                library.deleteSnippet(id: snippet.id)
                                reload()
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            }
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
