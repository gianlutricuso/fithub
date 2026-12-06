import SwiftUI

// MARK: - Vidrio

struct GlassCard: ViewModifier {
    var radius: CGFloat = 26
    var padding: CGFloat? = 16
    var border: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding ?? 0)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(LinearGradient(colors: [.white.opacity(0.07), .white.opacity(0.015)],
                                                 startPoint: .top, endPoint: .bottom))
                    )
            }
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(border.map { AnyShapeStyle($0) } ??
                                  AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.04)],
                                                               startPoint: .top, endPoint: .bottom)),
                                  lineWidth: 1)
            )
    }
}

extension View {
    func glass(radius: CGFloat = 26, padding: CGFloat? = 16, border: Color? = nil) -> some View {
        modifier(GlassCard(radius: radius, padding: padding, border: border))
    }

    /// Entrada suave: sube y aparece, escalonado por índice.
    func rise(_ index: Int) -> some View { modifier(Rise(index: index)) }

    /// Fondo y estilo de una pantalla principal.
    func screen() -> some View {
        self
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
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
                withAnimation(.spring(response: 0.55, dampingFraction: 0.86).delay(Double(min(index, 8)) * 0.06)) {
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
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if live { PulseDot(color: kickerColor) }
                    Text(kicker.uppercased())
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(kickerColor)
                }
                Text(title)
                    .font(.system(size: 34, weight: .heavy))
                    .tracking(-0.5)
            }
            Spacer()
            if let trailing { trailing }
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(Theme.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
            .padding(.leading, 6)
    }
}

struct PulseDot: View {
    var color: Color
    @State private var on = false
    var body: some View {
        Circle().fill(color).frame(width: 7, height: 7)
            .opacity(on ? 0.35 : 1)
            .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { on = true } }
    }
}

// MARK: - Piezas

struct IconChip: View {
    let icon: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var colors: [Color] = [Theme.lime, Theme.green]
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: (colors.last ?? Theme.green).opacity(0.35), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct TintButtonStyle: ButtonStyle {
    var color: Color = .white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(color.opacity(configuration.isPressed ? 0.2 : 0.12),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

struct ValueStepper: View {
    let text: String
    let minus: () -> Void
    let plus: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button(action: minus) { Image(systemName: "minus").frame(width: 32, height: 32) }
            Text(text)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .frame(minWidth: 66)
                .contentTransition(.numericText())
            Button(action: plus) { Image(systemName: "plus").frame(width: 32, height: 32) }
        }
        .foregroundStyle(.white)
        .buttonStyle(PressStyle())
        .padding(2)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Opción seleccionable con radio (objetivo, actividad, modelo de IA).
struct OptionRow: View {
    let selected: Bool
    var icon: String? = nil
    var iconColor: Color = Theme.green
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let icon { IconChip(icon: icon, color: selected ? iconColor : Theme.sub, size: 38) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                    Text(detail).font(.system(size: 12)).foregroundStyle(Theme.sub)
                }
                Spacer()
                ZStack {
                    Circle().strokeBorder(selected ? Theme.green : .white.opacity(0.25), lineWidth: 2)
                    if selected {
                        Circle().fill(Theme.green)
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.black)
                    }
                }
                .frame(width: 24, height: 24)
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(selected ? Theme.green.opacity(0.1) : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(selected ? Theme.green.opacity(0.35) : .clear, lineWidth: 1))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selected)
    }
}

/// Fila con ícono, texto y un control a la derecha.
struct SettingRow<Trailing: View>: View {
    var icon: String? = nil
    var color: Color = Theme.sub
    let title: String
    var detail: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            if let icon { IconChip(icon: icon, color: color, size: 36) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16, weight: .semibold))
                if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Theme.sub) }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 10)
    }
}

struct Divider8: View {
    var body: some View { Rectangle().fill(Theme.line).frame(height: 1) }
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
                Capsule().fill(color.opacity(0.16))
                Capsule().fill(color)
                    .frame(width: max(g.size.width * min(max(shown, 0), 1), height))
                    .shadow(color: color.opacity(0.5), radius: 4)
            }
        }
        .frame(height: height)
        .onAppear { withAnimation(.spring(response: 1.0, dampingFraction: 0.9).delay(0.15)) { shown = value } }
        .onChange(of: value) { _, v in withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { shown = v } }
    }
}

struct MacroColumn: View {
    let name: String
    let value: Double
    let goal: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8).shadow(color: color, radius: 4)
                Text(name).font(.system(size: 12, weight: .semibold))
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                AnimatedNumber(value: value).font(.system(size: 17, weight: .bold, design: .rounded))
                Text("/ \(Int(goal)) g").font(.system(size: 12)).foregroundStyle(Theme.sub)
            }
            ProgressBar(value: goal > 0 ? value / goal : 0, color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                AnimatedNumber(value: value, decimals: decimals, grouped: grouped)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.6)
                if !unit.isEmpty { Text(unit).font(.system(size: 13)).foregroundStyle(Theme.sub) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(radius: 22, padding: 14)
    }
}

extension ActivityKind {
    var color: Color {
        switch self {
        case .walk: return Theme.blue
        case .run: return Theme.green
        case .bike: return Theme.orange
        }
    }
}

struct WorkoutRow: View {
    let workout: Workout

    var body: some View {
        HStack(spacing: 12) {
            IconChip(icon: workout.kind.icon, color: workout.kind.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.kind.title).font(.system(size: 16, weight: .semibold))
                Text(workout.startDate.formatted(.dateTime.weekday(.wide).day().month().hour().minute()))
                    .font(.system(size: 12)).foregroundStyle(Theme.sub)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Fmt.km(workout.distanceMeters)) km").font(.system(size: 15, weight: .bold, design: .rounded))
                Text(Fmt.duration(workout.movingSeconds)).font(.system(size: 12)).foregroundStyle(Theme.sub)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

struct Avatar: View {
    var size: CGFloat = 60
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Theme.green, Theme.blue], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .offset(y: size * 0.05)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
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
    var icon: String
    var text: String
    var color: Color = Theme.green
}

struct ToastView: View {
    let toast: Toast
    var body: some View {
        HStack(spacing: 12) {
            IconChip(icon: toast.icon, color: toast.color, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text("FITHUB · ahora").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.sub)
                Text(toast.text).font(.system(size: 14, weight: .semibold))
            }
            Spacer()
        }
        .glass(radius: 22, padding: 13)
        .padding(.horizontal, 12)
    }
}
