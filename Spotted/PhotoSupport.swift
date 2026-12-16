import SpottedCore
import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Where the current photo came from. A photo taken just now may use the
/// device's current location; a photo picked from a library may not.
enum PhotoOrigin: Equatable {
    case camera
    case continuityCamera
    case library
    case file

    var isFreshCapture: Bool { self == .camera || self == .continuityCamera }

    var label: String {
        switch self {
        case .camera: "Taken with this iPhone"
        case .continuityCamera: "Taken with iPhone (Continuity Camera)"
        case .library: "From your photo library"
        case .file: "From a file"
        }
    }
}

struct SelectedPhoto: Equatable {
    let id = UUID()
    let data: Data
    let origin: PhotoOrigin
    let metadata: PhotoMetadata
    /// When the photo was taken: from its metadata, or now for a fresh capture.
    /// Nil when unknown; never the time it was picked.
    let capturedAt: Date?

    init(data: Data, origin: PhotoOrigin) {
        self.data = data
        self.origin = origin
        let metadata = PhotoMetadata.read(from: data)
        self.metadata = metadata
        self.capturedAt = metadata.capturedAt ?? (origin.isFreshCapture ? Date() : nil)
    }

    static func == (lhs: SelectedPhoto, rhs: SelectedPhoto) -> Bool { lhs.id == rhs.id }
}

extension Image {
    init?(photoData: Data) {
        #if os(iOS)
        guard let image = UIImage(data: photoData) else { return nil }
        self.init(uiImage: image)
        #elseif os(macOS)
        guard let image = NSImage(data: photoData) else { return nil }
        self.init(nsImage: image)
        #else
        return nil
        #endif
    }
}

#if os(iOS)
/// Wraps the system camera. The photo it returns has no GPS of its own.
struct CameraPicker: UIViewControllerRepresentable {
    var onCapture: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    init(onCapture: @escaping (Data) -> Void) {
        self.onCapture = onCapture
    }

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker

        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage,
               let data = image.jpegData(compressionQuality: 0.9) {
                parent.onCapture(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
#endif

/// Shown before any photo is chosen.
struct PhotoPlaceholder: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.22, blue: 0.28),
                    Color(red: 0.39, green: 0.34, blue: 0.31)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 10) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 44, weight: .semibold))
                Text("Spot it? Add a photo.")
                    .font(.headline)
            }
            .foregroundStyle(.white.opacity(0.9))
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("No photo yet")
    }
}

#if os(iOS)
/// Shrinks a photo before it's sent to the AI server: at most 1600 px on the
/// long side, JPEG at 80 %. Keeps uploads to a few hundred KB.
enum PhotoResizer {
    static func jpegForUpload(_ data: Data, maxPixels: CGFloat = 1600) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let size = image.size
        let scale = min(1, maxPixels / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}
#endif
