import SwiftUI

/// Loads an on-disk preview again when its artwork is saved or the library is reloaded.
struct ArtworkFilePreview<Content: View>: View {
    let url: URL
    let revision: UUID
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    @State private var phase: AsyncImagePhase = .empty

    private struct Request: Equatable {
        let url: URL
        let revision: UUID
    }

    var body: some View {
        content(phase)
            .task(id: Request(url: url, revision: revision)) {
                let location = url
                let result = await Task.detached(priority: .utility) {
                    Result {
                        let data = try Data(contentsOf: location)
                        let decoded = location.pathExtension.lowercased() == "gif"
                            ? GIFExporter.poster(data: data)
                            : ImageProcessing.decodeCGImage(data: data)
                        guard let image = decoded else {
                            throw ArtworkLibraryError.decodeFailure
                        }
                        return image
                    }
                }.value
                guard !Task.isCancelled else { return }
                switch result {
                case .success(let image):
                    phase = .success(Image(decorative: image, scale: 1))
                case .failure(let error):
                    phase = .failure(error)
                }
            }
    }
}
