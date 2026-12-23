import CoreImage.CIFilterBuiltins
import SwiftUI

/// QR code net à toutes les tailles, toujours noir sur blanc pour être lisible.
struct CodeQR: View {
    let texte: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.white)
            if let image {
                Image(uiImage: image).interpolation(.none).resizable().scaledToFit().padding(16)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else {
                ProgressView()
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 340)
        .task(id: texte) {
            let rendue = Self.rendre(texte)
            withAnimation(.spring) { image = rendue }
        }
        .accessibilityElement()
        .accessibilityLabel("QR code de ta carte")
        .accessibilityAddTraits(.isImage)
    }

    static func rendre(_ texte: String) -> UIImage? {
        let filtre = CIFilter.qrCodeGenerator()
        filtre.message = Data(texte.utf8)
        filtre.correctionLevel = "L"
        guard let brute = filtre.outputImage, let cg = CIContext().createCGImage(brute, from: brute.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
