import SwiftUI

// MARK: - Vidrio (mismos valores que la maqueta)

struct GlassSurface: View {
    var radius: CGFloat = 26
    var border: Color? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(LinearGradient(colors: [.white.opacity(0.085), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(border ?? .white.opacity(0.09), lineWidth: 1))
            .overlay(
                // brillo del borde superior
                shape.inset(by: 1).stroke(LinearGradient(stops: [.init(color: .white.opacity(0.13), location: 0),
                                                                 .init(color: .clear, location: 0.18)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
    }
}

struct GlassCard: ViewModifier {
    var radius: CGFloat = 26
    var padding: CGFloat = 16
    var border: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity)
            .background(GlassSurface(radius: radius, border: border))
    }
}

extension View {
    func glass(radius: CGFloat = 26, padding: CGFloat = 16, border: Color? = nil) -> some View {
        modifier(GlassCard(radius: radius, padding: padding, border: border))
    }

    /// Entrada suave: sube y aparece, escalonado por índice.
    func rise(_ index: Int) -> some View { modifier(Rise(index: index)) }

    /// Fondo y estilo de una pantalla principal.
    func screen() -> some View {
        self
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(Demo.scrolledDown ? .bottom : nil)
            .background(AppBackground())
            .overlay(alignment: .top) { StatusBarFade() }
            .toolbar(.hidden, for: .navigationBar)
    }

    /// Márgenes del contenido de una pantalla.
    func page() -> some View {
        self.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 110)
    }
}

/// Oscurece suavemente lo que pasa por debajo de la barra de estado.
struct StatusBarFade: View {
    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [.black.opacity(0.92), .black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: g.safeAreaInsets.top + 8)
                .offset(y: -g.safeAreaInsets.top)
        }
        .allowsHitTesting(false)
    }
}

struct Rise: ViewModifier {
    let index: Int
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : 14)
            .scaleEffect(on ? 1 : 0.985)
            .onAppear {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.55).delay(Double(min(index, 8)) * 0.06)) {
                    on = true
                }
            }
    }
}

// MARK: - Encabezados

struct ScreenHeader: View {
    let kicker: String
    let title: String
    var kickerColor: Color = Theme.sub
    var live = false
    var trailing: AnyView? = nil

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if live { PulseDot(color: kickerColor) }
                    Text(kicker.uppercased())
                        .scaled(13, .semibold)
                        .tracking(0.6)
                        .foregroundStyle(kickerColor)
                }
                Text(title)
                    .scaled(34, .heavy)
                    .tracking(-0.8)
            }
            .padding(.horizontal, 4)
            Spacer()
            if let trailing { trailing }
        }
        .padding(.bottom, 2)
    }
}

/// Botón redondo de vidrio del encabezado.
struct RoundGlassButton: View {
    let icon: String
    /// Lo que dice VoiceOver.
    let label: String
    var color: Color = Theme.text
    var bold = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Ic(icon, 21, bold: bold)
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(GlassSurface(radius: 22))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .scaled(13, .semibold)
            .tracking(0.5)
            .foregroundStyle(Theme.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
            .padding(.bottom, -4)
            .padding(.leading, 6)
    }
}

struct PulseDot: View {
    var color: Color
    @State private var on = false
    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
            .opacity(on ? 0.25 : 1)
            .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { on = true } }
    }
}

// MARK: - Piezas

struct IconChip: View {
    let icon: String
    let color: Color
    var size: CGFloat = 42
    var iconSize: CGFloat = 20
    var fill: Color? = nil

    var body: some View {
        Ic(icon, iconSize)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(fill ?? color.opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.33, style: .continuous))
    }
}

/// Etiqueta de botón: ícono propio + texto.
struct IconText: View {
    let icon: String
    let text: String
    var size: CGFloat = 20
    var bold = true

    var body: some View {
        HStack(spacing: 8) {
            Ic(icon, size, bold: bold)
            Text(text)
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaled(16, .semibold)
            .foregroundStyle(Color(hex: 0x03170a))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(LinearGradient(colors: [Color(hex: 0x5ff590), Color(hex: 0x25d65f)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Theme.green.opacity(0.35), radius: 12, y: 8)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Botón de la IA (degradado naranja, rosa y violeta).
struct AIButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaled(16, .semibold)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Theme.ai, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Theme.magenta.opacity(0.35), radius: 14, y: 8)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct TintButtonStyle: ButtonStyle {
    var color: Color? = nil
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .scaled(16, .semibold)
            .foregroundStyle(color ?? Theme.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(color?.opacity(0.16) ?? .white.opacity(0.08), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(color == nil ? 0.08 : 0), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// Selector en forma de píldora (actividad, género).
struct PillSegment<T: Hashable>: View {
    let options: [(value: T, title: String, icon: String?)]
    @Binding var selection: T
    var inset: CGFloat = 4
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { o in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selection = o.value }
                } label: {
                    HStack(spacing: 6) {
                        if let icon = o.icon { Ic(icon, 17) }
                        Text(o.title).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .scaled(13, .semibold)
                    .foregroundStyle(selection == o.value ? Theme.text : Theme.sub)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if selection == o.value {
                            Capsule().fill(.white.opacity(0.13)).matchedGeometryEffect(id: "sel", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(selection == o.value ? .isSelected : [])
            }
        }
        .padding(inset)
        .background(GlassSurface(radius: 30))
    }
}

struct ValueStepper: View {
    let text: String
    let minus: () -> Void
    let plus: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button(action: minus) { Text("−").frame(width: 32, height: 32).contentShape(Rectangle()) }
                .accessibilityLabel(Text(verbatim: "Menos, \(text)"))
            Text(text)
                .scaled(15, .semibold, digits: true)
                .foregroundStyle(Theme.text)
                .frame(minWidth: 62)
                .lineLimit(1)
                .contentTransition(.numericText())
            Button(action: plus) { Text("+").frame(width: 32, height: 32).contentShape(Rectangle()) }
                .accessibilityLabel(Text(verbatim: "Más, \(text)"))
        }
        .scaled(20)
        .foregroundStyle(Theme.sub)
        .buttonStyle(PressStyle())
        .padding(2)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Opción seleccionable con radio (objetivo, actividad, modelo de IA).
struct OptionRow: View {
    let selected: Bool
    var icon: String? = nil
    var iconColor: Color = Theme.green
    var chipFill: Color = .white.opacity(0.07)
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            HStack(spacing: 12) {
                if let icon {
                    IconChip(icon: icon, color: selected ? iconColor : Theme.sub, size: 38, fill: chipFill)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).scaled(16, .semibold).foregroundStyle(Theme.text)
                    Text(detail).scaled(12).foregroundStyle(Theme.sub)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                ZStack {
                    Circle().strokeBorder(selected ? Theme.green : Theme.faint, lineWidth: 2)
                    if selected {
                        Circle().fill(Theme.green)
                        Ic("check", 14, bold: true).foregroundStyle(Color(hex: 0x03170a))
                            .transition(.scale)
                    }
                }
                .frame(width: 22, height: 22)
            }
            .padding(12)
            .background(shape.fill(selected ? Theme.green.opacity(0.1) : .clear))
            .overlay(shape.strokeBorder(selected ? Theme.green.opacity(0.35) : .clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selected)
    }
}

/// Fila con ícono, texto y un control a la derecha.
struct SettingRow<Trailing: View>: View {
    var icon: String? = nil
    var color: Color = Theme.sub
    var chip = false
    let title: String
    var detail: String? = nil
    var titleWeight: Font.Weight = .regular
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                if chip { IconChip(icon: icon, color: color, size: 36, iconSize: 19) }
                else { Ic(icon, 20).foregroundStyle(color) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).scaled(16, detail == nil ? titleWeight : .semibold)
                if let detail { Text(detail).scaled(12).foregroundStyle(Theme.sub) }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 11)
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(Theme.line).frame(height: 1) }
}

struct VerticalHairline: View {
    var height: CGFloat = 40
    var body: some View { Rectangle().fill(Theme.line).frame(width: 1, height: height) }
}

// MARK: - Números que cuentan hacia arriba

struct CountingText: View, Animatable {
    var value: Double
    var decimals: Int = 0
    var grouped = false

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text(Self.format(value, decimals: decimals, grouped: grouped)) }

    static func format(_ v: Double, decimals: Int, grouped: Bool) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "es_AR")
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        f.usesGroupingSeparator = grouped
        f.decimalSeparator = "."
        return f.string(from: NSNumber(value: v)) ?? "\(Int(v))"
    }
}

struct AnimatedNumber: View {
    let value: Double
    var decimals: Int = 0
    var grouped = false
    @State private var shown: Double = 0

    var body: some View {
        CountingText(value: shown, decimals: decimals, grouped: grouped)
            .monospacedDigit()
            .onAppear { withAnimation(.easeOut(duration: 1.0)) { shown = value } }
            .onChange(of: value) { _, v in withAnimation(.easeOut(duration: 0.6)) { shown = v } }
    }
}

// MARK: - Barras

struct ProgressBar: View {
    var value: Double
    var color: Color
    var height: CGFloat = 6
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08))
                Capsule().fill(color)
                    .frame(width: g.size.width * min(max(shown, 0), 1))
            }
        }
        .frame(height: height)
        .onAppear { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9).delay(0.25)) { shown = value } }
        .onChange(of: value) { _, v in withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { shown = v } }
    }
}

/// Barras por día (historial de recorridos y de calorías).
struct DayBar: Identifiable {
    let id = UUID()
    var label: String
    var value: Double
    var colors: [Color]
    var glow = false
}

struct DayBars: View {
    let bars: [DayBar]
    var maxValue: Double
    var height: CGFloat = 80
    var goal: Double? = nil
    @State private var on = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 9) {
            ForEach(Array(bars.enumerated()), id: \.element.id) { i, b in
                VStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(LinearGradient(colors: b.colors, startPoint: .top, endPoint: .bottom))
                        .frame(height: max(maxValue > 0 ? CGFloat(b.value / maxValue) * height : 0, 4))
                        .shadow(color: b.glow ? Theme.green.opacity(0.35) : .clear, radius: 6)
                        .scaleEffect(y: on ? 1 : 0, anchor: .bottom)
                        .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.8).delay(Double(i) * 0.04), value: on)
                    Text(b.label).scaled(11).foregroundStyle(Theme.sub).dynamicTypeSize(...DynamicTypeSize.large)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(b.label): \(b.value.formatted(.number.precision(.fractionLength(0...1))))"))
            }
        }
        .frame(height: height + 20, alignment: .bottom)
        .overlay(alignment: .bottom) {
            if let goal, maxValue > 0 {
                Line().stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .frame(height: 1)
                    .offset(y: -(CGFloat(goal / maxValue) * height + 19))
            }
        }
        .onAppear { on = true }
    }

    private struct Line: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            return p
        }
    }

    static func label(_ date: Date) -> String {
        ["D", "L", "M", "X", "J", "V", "S"][Calendar.current.component(.weekday, from: date) - 1]
    }
}

struct MacroColumn: View {
    let name: String
    let value: Double
    let goal: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8).shadow(color: color, radius: 4)
                Text(name).scaled(12, .semibold)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                AnimatedNumber(value: value).scaled(17, .bold)
                Text(verbatim: "/ \(Int(goal)) g").scaled(12, .medium).foregroundStyle(Theme.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            ProgressBar(value: goal > 0 ? value / goal : 0, color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct StatTile: View {
    let icon: String
    let title: String
    let value: Double
    var unit: String = ""
    var decimals = 0
    var grouped = false
    let color: Color
    var text: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Ic(icon, 17)
                Text(title).scaled(13, .semibold).lineLimit(1)
            }
            .foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Group {
                    if let text { Text(text).monospacedDigit() }
                    else { AnimatedNumber(value: value, decimals: decimals, grouped: grouped) }
                }
                .scaled(30, .bold)
                .tracking(-0.5)
                if !unit.isEmpty { Text(unit).scaled(14, .medium).foregroundStyle(Theme.sub) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .glass(padding: 14)
    }
}

extension ActivityKind {
    var color: Color { Theme.green }
}

struct WorkoutRow: View {
    let workout: Workout

    var body: some View {
        HStack(spacing: 12) {
            IconChip(icon: workout.kind.icon, color: Theme.green, iconSize: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.kind.title).scaled(16, .semibold)
                Text(verbatim: "\(Fmt.day(workout.startDate)) · \(Fmt.clock(workout.startDate))")
                    .scaled(13).foregroundStyle(Theme.sub)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(verbatim: "\(Fmt.km(workout.distanceMeters)) km").scaled(16, .bold, digits: true)
                Text(Fmt.duration(workout.movingSeconds)).scaled(13, digits: true).foregroundStyle(Theme.sub)
            }
            Ic("chev", 16).foregroundStyle(Theme.faint)
        }
        .foregroundStyle(Theme.text)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Logo de FitHub (anillo verde).
struct AppLogo: View {
    var size: CGFloat = 38
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x18241c), Color(hex: 0x07090a)], startPoint: .top, endPoint: .bottom))
            RingArc(progress: 0.72, lineWidth: size * 0.1, colors: [Color(hex: 0xd4f53e), Color(hex: 0x2fe07a)],
                    animated: false)
                .padding(size * 0.19)
        }
        .frame(width: size, height: size)
    }
}

/// Aviso flotante (estilo notificación de iOS) dentro de la app.
struct Toast: Equatable {
    let id = UUID()
    var icon: String
    var text: String
    var color: Color = Theme.green
    /// Si está, el aviso trae el botón Deshacer.
    var undo: (@MainActor () -> Void)? = nil

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

struct ToastView: View {
    let toast: Toast
    var body: some View {
        HStack(spacing: 12) {
            IconChip(icon: toast.icon, color: toast.color, size: 36, iconSize: 19)
            VStack(alignment: .leading, spacing: 1) {
                Text("FITHUB · ahora").scaled(12, .semibold).foregroundStyle(Theme.sub)
                Text(toast.text).scaled(14, .semibold)
            }
            Spacer(minLength: 0)
            if let undo = toast.undo {
                Button {
                    Router.shared.toast = nil
                    undo()
                } label: {
                    Text("Deshacer").scaled(15, .bold).foregroundStyle(Theme.green)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .fixedSize()
            }
        }
        .padding(13)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(GlassSurface(radius: 26))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 12)
    }
}
