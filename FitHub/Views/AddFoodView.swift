import SwiftUI
import SwiftData
import PhotosUI

struct AddFoodView: View {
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

    private static let meals = ["Desayuno", "Almuerzo", "Merienda", "Cena", "Snack"]

    private static func guessMeal() -> String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<11: return "Desayuno"
        case 11..<15: return "Almuerzo"
        case 15..<19: return "Merienda"
        case 19..<24: return "Cena"
        default: return "Snack"
        }
    }

    private var hasKey: Bool { ClaudeService.hasKey }
    private var canAnalyze: Bool {
        hasKey && !loading && (image != nil || !text.trimmingCharacters(in: .whitespaces).isEmpty)
    }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && calories > 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    photoCard
                    describeCard
                    if showResult { resultCard.transition(.move(edge: .bottom).combined(with: .opacity)) }
                    if !showResult {
                        Button("Completar a mano") { withAnimation(.spring) { showResult = true } }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.sub)
                    }
                }
                .padding(16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle("Agregar comida")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.bold().disabled(!canSave)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(image: $image).ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        withAnimation(.spring) { image = img }
                    }
                }
            }
        }
        .presentationBackground(.black)
    }

    // MARK: Foto

    private var photoCard: some View {
        VStack(spacing: 12) {
            ZStack {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(height: 220).frame(maxWidth: .infinity).clipped()
                        .overlay(alignment: .topTrailing) {
                            Button { withAnimation { self.image = nil; photoItem = nil } } label: {
                                Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                                    .frame(width: 30, height: 30).background(.ultraThinMaterial, in: Circle())
                            }
                            .padding(10)
                        }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "camera.viewfinder").font(.system(size: 44, weight: .light)).foregroundStyle(Theme.green)
                        Text("Sacale una foto a tu plato").font(.system(size: 16, weight: .semibold))
                        Text("La IA reconoce la comida y estima las porciones").font(.system(size: 12)).foregroundStyle(Theme.sub)
                    }
                    .frame(height: 180).frame(maxWidth: .infinity)
                    .background(RadialGradient(colors: [Theme.green.opacity(0.14), .clear], center: .center, startRadius: 0, endRadius: 160))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            HStack(spacing: 10) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: { Label("Cámara", systemImage: "camera.fill") }
                        .buttonStyle(TintButtonStyle(color: Theme.green))
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Galería", systemImage: "photo.on.rectangle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .glass(padding: 12)
    }

    // MARK: Descripción + IA

    private var describeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Contale qué comiste").font(.system(size: 15, weight: .bold))
            TextField("Ej: 2 porciones de milanesa con puré", text: $text, axis: .vertical)
                .lineLimit(2...5)
                .padding(12)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Button { analyze() } label: {
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(.black) } else { Image(systemName: "sparkles") }
                    Text(loading ? "Analizando…" : "Analizar con IA")
                }
            }
            .buttonStyle(PrimaryButtonStyle(colors: [Theme.magenta, Theme.purple]))
            .disabled(!canAnalyze)
            .opacity(canAnalyze || loading ? 1 : 0.45)

            if !hasKey {
                Text("Para el análisis automático cargá tu API key de Claude en Cuenta. También podés completar todo a mano.")
                    .font(.system(size: 12)).foregroundStyle(Theme.sub)
            }
            if let errorText {
                Text(errorText).font(.system(size: 13)).foregroundStyle(Theme.pink)
            }
        }
        .glass()
    }

    // MARK: Resultado editable

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Resultado").font(.system(size: 15, weight: .bold))
                Spacer()
                if viaClaude, let c = analysis?.confidence {
                    Label("Confianza \(c)", systemImage: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.magenta)
                }
            }
            TextField("Nombre de la comida", text: $name)
                .font(.system(size: 17, weight: .semibold))
                .padding(12)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.meals, id: \.self) { m in
                        Button { withAnimation(.spring(response: 0.3)) { meal = m } } label: {
                            Text(m).font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(meal == m ? .black : .white)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(meal == m ? AnyShapeStyle(Theme.green) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }

            HStack(spacing: 8) {
                numberBox("kcal", $calories, Theme.green)
                numberBox("Proteína", $protein, Theme.pink)
                numberBox("Carbos", $carbs, Theme.orange)
                numberBox("Grasas", $fat, Theme.blue)
            }

            if let items = analysis?.items, !items.isEmpty {
                VStack(spacing: 6) {
                    ForEach(items.indices, id: \.self) { i in
                        HStack {
                            Text(items[i].name)
                            if let g = items[i].grams { Text("\(Int(g)) g").foregroundStyle(Theme.sub) }
                            Spacer()
                            Text("\(Int(items[i].calories ?? 0)) kcal").foregroundStyle(Theme.sub)
                        }
                        .font(.system(size: 13))
                    }
                }
                .padding(12)
                .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if !notes.isEmpty {
                Text(notes).font(.system(size: 12)).foregroundStyle(Theme.sub)
            }

            Button { save() } label: { Label("Guardar comida", systemImage: "checkmark") }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.45)
        }
        .glass()
    }

    private func numberBox(_ title: String, _ value: Binding<Double>, _ color: Color) -> some View {
        VStack(spacing: 4) {
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.sub)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @MainActor
    private func analyze() {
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
                    calories = (r.calories ?? 0).rounded()
                    protein = (r.protein_g ?? 0).rounded()
                    carbs = (r.carbs_g ?? 0).rounded()
                    fat = (r.fat_g ?? 0).rounded()
                    notes = r.notes ?? ""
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
            name: name.trimmingCharacters(in: .whitespaces), meal: meal, calories: calories,
            protein: protein, carbs: carbs, fat: fat, notes: notes, viaClaude: viaClaude,
            imageData: image?.resizedJPEG(maxSide: 600, quality: 0.6)
        )
        context.insert(entry)
        try? context.save()
        WidgetBridge.refresh(context: context)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Router.shared.show(Toast(icon: "checkmark", text: "Sumaste \(Int(calories)) kcal · \(meal)"))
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
