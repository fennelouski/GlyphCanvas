import SwiftUI

struct GalleryFolderPicker: View {
    let artworkID: UUID

    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var creatingFolder = false
    @State private var folderName = ""
    @State private var moveError: String?
    @FocusState private var folderNameFocused: Bool

    private var currentFolderID: UUID? {
        library.entries.first { $0.id == artworkID }?.folderID
    }

    var body: some View {
        NavigationStack {
            Group {
                if creatingFolder {
                    Form {
                        TextField("Folder name", text: $folderName)
                            .focused($folderNameFocused)
                            .onAppear { folderNameFocused = true }
                    }
                } else {
                    List {
                        Button("New Folder", systemImage: "folder.badge.plus") {
                            folderName = ""
                            creatingFolder = true
                        }
                        Section {
                            destination(nil)
                            ForEach(library.folders) { folder in
                                destination(folder)
                            }
                        }
                    }
                }
            }
            .navigationTitle(creatingFolder ? "New Folder" : "Move to Folder")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if creatingFolder { creatingFolder = false } else { dismiss() }
                    }
                }
                if creatingFolder {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            move { try library.moveArtwork(id: artworkID, toNewFolderNamed: folderName) }
                        }
                        .disabled(folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .alert("Could not save changes", isPresented: Binding(
                get: { moveError != nil },
                set: { if !$0 { moveError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(moveError ?? "")
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 300)
        #endif
    }

    private func destination(_ folder: ArtworkFolder?) -> some View {
        Button {
            move { try library.moveArtwork(id: artworkID, to: folder?.id) }
        } label: {
            HStack {
                Label {
                    if let folder {
                        Text(folder.name)
                    } else {
                        Text("No Folder")
                    }
                } icon: {
                    Image(systemName: folder == nil ? "square.grid.2x2" : "folder")
                }
                if currentFolderID == folder?.id {
                    Spacer()
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityAddTraits(currentFolderID == folder?.id ? .isSelected : [])
    }

    private func move(_ action: () throws -> Void) {
        do {
            try action()
            dismiss()
        } catch {
            moveError = error.localizedDescription
        }
    }
}
