import SwiftUI

struct GalleryRenameSheet: View {
    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.dismiss) private var dismiss

    private let artworkID: UUID
    @State private var title: String
    @State private var saveError: String?
    @FocusState private var titleFocused: Bool

    init(entry: ArtworkIndexEntry) {
        artworkID = entry.id
        _title = State(initialValue: entry.displayTitle)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Artwork name", text: $title)
                    .focused($titleFocused)
                    .submitLabel(.done)
                    .onSubmit(save)
            }
            .navigationTitle("Rename")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save)
                        .disabled(!canSave)
                }
            }
            .onAppear { titleFocused = true }
            .alert("Could not save changes", isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveError ?? "")
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #elseif os(macOS)
        .frame(minWidth: 380, minHeight: 180)
        #endif
    }

    private func save() {
        guard canSave else { return }
        do {
            try library.renameArtwork(id: artworkID, title: title)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
