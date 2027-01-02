import SwiftUI
import SwiftData
import PhotosUI

/// Barra superior de las hojas: botón, título y acción.
struct SheetHeader<Leading: View, Trailing: View>: View {
    let title: String
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        ZStack {
            Text(title).scaled(17, .bold)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 92)   // lugar para los botones de los costados
            HStack {
                leading()
                Spacer()
                trailing()
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 16)
        .padding(.top, 22)
        .padding(.bottom, 10)
    }
}

extension View {
    /// Fondo de las hojas, como en la maqueta.
    func sheetStyle() -> some View {
        self
            .presentationBackground(Color(hex: 0x161618, alpha: 0.96))
            .presentationCornerRadius(30)
            .presentationDragIndicator(.visible)
    }
}

struct AddFoodView: View {
    /// Día al que se suma; vacío = hoy.
    var day: Date? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var profile = Profile.shared

    @State private var image: UIImage?
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var text = ""

    @State private var loading = false
    @State private var errorText: String?
    @State private var analysis: FoodAnalysis?
    @State private var viaClaude = false

    @State private var name = ""
    @State private var meal = AddFoodView.guessMeal()
    @State private var calories: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0
    @State private var notes = ""
    @State private var showResult = false
    @State private var itemKcal: [Double] = []
    @ObservedObject private var saved = SavedMeals.shared
    @State private var keep = false
    @State private var showAllSaved = false
    @State private var showBarcode = false
    @State private var askDiscard = false
    @FocusState private var typing: Bool

    static let meals = ["Desayuno", "Almuerzo", "Merienda", "Cena", "Snack"]

    private static func guessMeal() -> String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<11: return "Desayuno"
        case 11..<15: return "Almuerzo"
        case 15..<19: return "Merienda"
        case 19..<24: return "Cena"
        default: return "Snack"
        }
    }

    private var hasKey: Bool { ClaudeService.hasKey || Demo.active }
    private var canAnalyze: Bool {
        hasKey && !loading && (image != nil || !text.trimmingCharacters(in: .whitespaces).isEmpty)
    }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && calories > 0 }
    /// Hay algo que se perdería al cerrar.
    private var dirty: Bool {
        loading || image != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || (showResult && (calories > 0 || !name.isEmpty))
    }
    private var modelName: String { profile.model == ClaudeService.sonnetModel ? "Sonnet 5.5" : "Haiku 5.5" }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: day.map { "Agregar · \(Fmt.day($0))" } ?? "Agregar comida") {
                Button("Cancelar") { if dirty { askDiscard = true } else { dismiss() } }.scaled(16).foregroundStyle(Theme.sub)
            } trailing: {
                Button("Guardar") { save() }
                    .scaled(16, .bold)
                    .foregroundStyle(canSave ? Theme.green : Theme.faint)
                    .disabled(!canSave)
            }

            ScrollView {
                VStack(spacing: 12) {
                    if !showResult && !loading && image == nil && text.isEmpty && !saved.all.isEmpty {
                        savedList
                    }
                    photoCard
                    if image == nil && !showResult && !loading {
                        Button { showBarcode = true } label: { Text("Escanear código de barras") }
                            .buttonStyle(TintButtonStyle(color: Theme.blue))
                    }
                    describeField
                    Button { analyze() } label: {
                        IconText(icon: "sparkle", text: loading ? "Analizando…" : "Analizar con IA")
                    }
                    .buttonStyle(AIButtonStyle())
                    .disabled(loading)

                    Text(verbatim: hasKey ? "con Claude \(modelName)" : "Para analizar cargá tu API key de Claude en Cuenta.")
                        .scaled(12).foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .padding(.top, -6)

                    if let errorText {
                        Text(errorText).scaled(13).foregroundStyle(Theme.pink)
                    }
                    if loading {
                        VStack(spacing: 10) {
                            Shimmer(width: 0.6)
                            Shimmer()
                            Shimmer(width: 0.8)
                        }
                        .glass()
                    }
                    if showResult && !loading {
                        result.transition(.move(edge: .bottom).combined(with: .opacity))
                    } else if !loading {
                        Button("Completar a mano") { withAnimation(.spring) { showResult = true } }
                            .scaled(14, .semibold)
                            .foregroundStyle(Theme.sub)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(Theme.text)
        // Deslizar hacia abajo no cierra si hay algo cargado: se sale con Cancelar, que pregunta.
        .interactiveDismissDisabled(dirty)
        .confirmationDialog("¿Descartar esta comida?", isPresented: $askDiscard, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) { dismiss() }
            Button("Seguir editando", role: .cancel) {}
        } message: {
            Text("Todavía no la guardaste.")
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(image: $image).ignoresSafeArea()
        }
        .sheet(isPresented: $showBarcode) {
            BarcodeView { fill($0, $1, $2, $3, $4, $5) }
        }
        .onAppear {
            if Demo.open == "discard" {
                fill("Milanesa con puré", 350, 720, 38, 62, 34)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { askDiscard = true }
            }
            if Router.shared.openScanner {
                Router.shared.openScanner = false
                showBarcode = true
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    withAnimation(.spring) { image = img }
                }
            }
        }
        .sheetStyle()
    }

    // MARK: Guardadas

    private var savedList: some View {
        let list = showAllSaved ? saved.all : Array(saved.all.prefix(3))
        return VStack(spacing: 8) {
            SectionLabel("Guardadas · tocá para sumar a \(meal.lowercased())")
            VStack(spacing: 0) {
                ForEach(list) { m in
                    Button { add(m) } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).scaled(15, .semibold).lineLimit(1)
                                Text(verbatim: "\(Int(m.calories)) kcal · P \(Int(m.protein)) · C \(Int(m.carbs)) · G \(Int(m.fat))")
                                    .scaled(12).foregroundStyle(Theme.sub).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Ic("plus", 20).foregroundStyle(Theme.green)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Cambiar antes de sumar") { edit(m) }
                        Button("Quitar de guardadas", role: .destructive) { withAnimation { saved.remove(m) } }
                    }
                    if m.id != list.last?.id { Hairline() }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 4)
            .glass(padding: 0)
            if saved.all.count > 3 {
                Button(showAllSaved ? "Ver menos" : "Ver todas (\(saved.all.count))") {
                    withAnimation(.spring) { showAllSaved.toggle() }
                }
                .scaled(13, .semibold)
                .foregroundStyle(Theme.sub)
            }
        }
    }

    @MainActor
    private func add(_ m: SavedMeal) {
        name = m.name
        calories = m.calories
        protein = m.protein
        carbs = m.carbs
        fat = m.fat
        saved.markUsed(m)
        save()
    }

    private func fill(_ product: String, _ grams: Double, _ k: Double, _ p: Double, _ c: Double, _ f: Double) {
        withAnimation(.spring) {
            name = product
            calories = k
            protein = p
            carbs = c
            fat = f
            notes = "\(grams.formatted()) g o ml · valores de Open Food Facts"
            viaClaude = false
            analysis = nil
            itemKcal = []
            showResult = true
        }
    }

    private func edit(_ m: SavedMeal) {
        withAnimation(.spring) {
            name = m.name
            calories = m.calories
            protein = m.protein
            carbs = m.carbs
            fat = m.fat
            showResult = true
        }
    }

    // MARK: Foto

    @ViewBuilder private var photoCard: some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(height: 200).frame(maxWidth: .infinity).clipped()
                .overlay(alignment: .topTrailing) {
                    Button("Cambiar") { withAnimation { self.image = nil; photoItem = nil } }
                        .scaled(13, .semibold)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(10)
                }
                .mapFrame()
        } else {
            VStack(spacing: 0) {
                Ic("camera", 30)
                    .foregroundStyle(Theme.green)
                    .frame(width: 64, height: 64)
                    .background(LinearGradient(colors: [Theme.green.opacity(0.25), Theme.blue.opacity(0.25)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.bottom, 10)
                Text("Sacale una foto a tu comida").scaled(16, .bold)
                Text("La IA reconoce el plato y estima las porciones")
                    .scaled(13).foregroundStyle(Theme.sub)
                    .multilineTextAlignment(.center)
                    .padding(.top, 3).padding(.bottom, 14)
                HStack(spacing: 10) {
                    Button { if UIImagePickerController.isSourceTypeAvailable(.camera) { showCamera = true } } label: {
                        IconText(icon: "camera", text: "Cámara", size: 18, bold: false)
                    }
                    .buttonStyle(TintButtonStyle())
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        IconText(icon: "photo", text: "Galería", size: 18, bold: false)
                            .scaled(16, .semibold)
                            .foregroundStyle(Theme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
            }
            .padding(.vertical, 26).padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(GlassSurface(border: .clear))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
        }
    }

    private var describeField: some View {
        TextField("Contale qué comiste o aclarale algo. Ej: fideos con tuco, porción grande, con queso rallado",
                  text: $text, axis: .vertical)
            .scaled(15)
            .lineLimit(3...6)
            .focused($typing)
            .padding(.horizontal, 14).padding(.vertical, 13)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(typing ? Theme.green.opacity(0.5) : .white.opacity(0.08), lineWidth: 1))
    }

    // MARK: Resultado editable

    private var result: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Text(viaClaude ? "ESTIMACIÓN" : notes.isEmpty ? "A MANO" : "DEL PRODUCTO").scaled(12, .semibold).foregroundStyle(Theme.sub)
                TextField("Nombre de la comida", text: $name, axis: .vertical)
                    .scaled(18, .bold)
                    .multilineTextAlignment(.center)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0", value: $calories, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .fixedSize()
                    Text("kcal")
                }
                .scaled(46, .heavy)
                .foregroundStyle(LinearGradient(colors: [Theme.amber, Theme.magenta], startPoint: .leading, endPoint: .trailing))
                HStack(spacing: 8) {
                    macroBox("Proteína", $protein, Theme.pink)
                    macroBox("Carbos", $carbs, Theme.orange)
                    macroBox("Grasas", $fat, Theme.blue)
                }
                .padding(.top, 4)
            }
            .glass(padding: 18)

            PillSegment(options: Self.meals.map { (value: $0, title: $0, icon: String?.none) }, selection: $meal)

            if let items = analysis?.items, !items.isEmpty, itemKcal.count == items.count {
                SectionLabel("Detalle · podés corregirlo")
                VStack(spacing: 0) {
                    ForEach(items.indices, id: \.self) { i in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(items[i].name).scaled(16, .semibold)
                                if let g = items[i].grams {
                                    Text(verbatim: "\(Int(g)) g aprox.").scaled(12).foregroundStyle(Theme.sub)
                                }
                            }
                            Spacer()
                            TextField("0", value: itemBinding(i), format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .scaled(15, .semibold)
                                .padding(.horizontal, 9).padding(.vertical, 7)
                                .frame(width: 78)
                                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text("kcal").scaled(13).foregroundStyle(Theme.sub)
                        }
                        .padding(.vertical, 11)
                        if i < items.count - 1 { Hairline() }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 4)
                .glass(padding: 0)
            }

            if !notes.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Ic("sparkle", 18).foregroundStyle(Theme.pink)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(notes).scaled(13).foregroundStyle(Theme.sub).lineSpacing(3)
                        if let c = analysis?.confidence {
                            Text(verbatim: "Confianza: \(c).").scaled(13, .bold)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .glass()
            }

            Button { withAnimation(.spring) { keep.toggle() } } label: {
                IconText(icon: keep ? "check" : "plus",
                         text: keep ? "Se va a guardar para repetir" : "Guardar para repetir", size: 18, bold: false)
            }
            .buttonStyle(TintButtonStyle(color: keep ? Theme.green : Theme.text))

            Button { save() } label: { IconText(icon: "check", text: "Guardar comida") }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.35)
        }
    }

    private func macroBox(_ title: String, _ value: Binding<Double>, _ color: Color) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 3) {
                TextField("0", value: value, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .fixedSize()
                Text("g")
            }
            .scaled(17, .heavy)
            .foregroundStyle(color)
            Text(title).scaled(11).foregroundStyle(Theme.sub)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// Corregir un ingrediente ajusta el total y los macros en proporción.
    private func itemBinding(_ i: Int) -> Binding<Double> {
        Binding(get: { i < itemKcal.count ? itemKcal[i] : 0 }, set: { v in
            guard i < itemKcal.count else { return }
            itemKcal[i] = v
            let total = itemKcal.reduce(0, +)
            guard calories > 0, total > 0 else { calories = total; return }
            let f = total / calories
            calories = total.rounded()
            protein = (protein * f).rounded()
            carbs = (carbs * f).rounded()
            fat = (fat * f).rounded()
        })
    }

    @MainActor
    private func analyze() {
        typing = false
        guard canAnalyze else {
            errorText = hasKey ? "Sacá una foto o escribí qué comiste." : "Cargá tu API key de Claude en Cuenta."
            return
        }
        loading = true
        errorText = nil
        let currentText = text, currentImage = image, currentModel = profile.model
        Task {
            do {
                let r = try await ClaudeService.analyze(text: currentText, image: currentImage, model: currentModel)
                withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                    analysis = r
                    viaClaude = true
                    name = r.name ?? name
                    // El total es la suma del detalle, para que nunca se contradigan.
                    let sum = (r.items ?? []).reduce(0) { $0 + ($1.calories ?? 0).rounded() }
                    calories = sum > 0 ? sum : (r.calories ?? 0).rounded()
                    protein = (r.protein_g ?? 0).rounded()
                    carbs = (r.carbs_g ?? 0).rounded()
                    fat = (r.fat_g ?? 0).rounded()
                    notes = r.notes ?? ""
                    itemKcal = (r.items ?? []).map { ($0.calories ?? 0).rounded() }
                    showResult = true
                }
            } catch {
                errorText = error.localizedDescription
            }
            loading = false
        }
    }

    @MainActor
    private func save() {
        let entry = FoodEntry(
            date: FoodLogic.date(meal: meal, day: day, now: .now, calendar: .current),
            name: name.trimmingCharacters(in: .whitespaces), meal: meal, calories: calories,
            protein: protein, carbs: carbs, fat: fat, notes: notes, viaClaude: viaClaude,
            imageData: image?.resizedJPEG(maxSide: 600, quality: 0.6)
        )
        context.insert(entry)
        try? context.save()
        if keep {
            saved.keep(name: entry.name, calories: calories, protein: protein, carbs: carbs, fat: fat)
        }
        WidgetBridge.refresh(context: context)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Router.shared.show(Toast(icon: "check", text: "Sumaste \(Int(calories)) kcal · \(meal)\(day.map { " · \(Fmt.day($0))" } ?? "")"))
        dismiss()
    }
}

// MARK: - Cámara

struct CameraPicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.image = info[.originalImage] as? UIImage
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
