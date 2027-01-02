import SwiftUI

/// Letra que crece con el tamaño de texto elegido en iOS.
private struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let digits: Bool

    init(_ size: CGFloat, _ weight: Font.Weight, digits: Bool) {
        // Los títulos y números grandes crecen menos que el texto, como en iOS.
        _size = ScaledMetric(wrappedValue: size, relativeTo: size >= 28 ? .largeTitle : .body)
        self.weight = weight
        self.digits = digits
    }

    func body(content: Content) -> some View {
        let font = Font.system(size: size, weight: weight)
        content.font(digits ? font.monospacedDigit() : font)
    }
}

extension View {
    /// `digits`: números del mismo ancho, para que no bailen al cambiar.
    func scaled(_ size: CGFloat, _ weight: Font.Weight = .regular, digits: Bool = false) -> some View {
        modifier(ScaledFont(size, weight, digits: digits))
    }
}

/// En fila; con letra muy grande, uno debajo del otro.
struct AdaptiveRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    var spacing: CGFloat = 16
    var alignment: HorizontalAlignment = .center
    @ViewBuilder let content: () -> Content

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: alignment, spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        layout { content() }
    }
}

/// Tarjetas de a dos; con letra muy grande, de a una.
struct TileGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder let content: () -> Content

    var body: some View {
        let column = GridItem(.flexible(), spacing: 12)
        LazyVGrid(columns: type.isAccessibilitySize ? [column] : [column, column], spacing: 12) { content() }
    }
}
