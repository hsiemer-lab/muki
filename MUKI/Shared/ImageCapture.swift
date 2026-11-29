import PhotosUI
import SwiftUI
import UIKit

/// Kamera (UIImagePickerController) als SwiftUI-View. Fotos werden nicht gespeichert.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = Self.isAvailable ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

extension UIImage {
    /// Verkleinert auf höchstens `maxSide` Pixel (Spezifikation: 1024 px) und richtet das Bild auf.
    /// Ergebnis als `CGImage` für Vision und Foundation Models.
    func preparedCGImage(maxSide: CGFloat = 1024) -> CGImage? {
        let longest = max(size.width, size.height)
        let scale = longest > maxSide ? maxSide / longest : 1
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.cgImage
    }
}

/// Zwei Wege zum Foto: Kamera oder Fotomediathek.
struct PhotoSourceButtons: View {
    let onImage: (UIImage) -> Void
    @State private var showsCamera = false
    @State private var libraryItem: PhotosPickerItem?

    var body: some View {
        HStack(spacing: 12) {
            if CameraPicker.isAvailable {
                Button {
                    showsCamera = true
                } label: {
                    Label("Foto aufnehmen", systemImage: "camera").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            PhotosPicker(selection: $libraryItem, matching: .images) {
                Label("Aus Fotos", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker(onImage: onImage).ignoresSafeArea()
        }
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    onImage(image)
                }
                libraryItem = nil
            }
        }
    }
}
