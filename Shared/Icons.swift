import SwiftUI

/// Íconos propios de FitHub (los mismos de la maqueta).
struct Ic: View {
    let name: String
    var size: CGFloat = 22
    var bold = false

    init(_ name: String, _ size: CGFloat = 22, bold: Bool = false) {
        self.name = name
        self.size = size
        self.bold = bold
    }

    var body: some View {
        Image("ic_\(name)\(bold ? "_bold" : "")")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)   // siempre acompaña a un texto o a un botón con nombre
    }
}
