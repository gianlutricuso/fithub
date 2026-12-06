import SwiftUI
import SwiftData
import PhotosUI

struct AddFoodView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("claudeModel") private var model = ClaudeService.defaultModel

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

    private var hasKey: Bool { !(Keychain.get(ClaudeService.keyName) ?? "").isEmpty }
    private var canAnalyze: Bool {
        hasKey && !loading && (image != nil || !text.trimmingCharacters(in: .whitespaces).isEmpty)
    }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && calories > 0 }

    var body: some View {
        Form {
            Section("1 · Foto (opcional)") {
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                HStack {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: { Label("Cámara", systemImage: "camera") }
                            .buttonStyle(.bordered)
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Galería", systemImage: "photo")
                    }
                    .buttonStyle(.bordered)
                    if image != nil {
                        Spacer()
                        Button(role: .destructive) { image = nil; photoItem = nil } label: { Image(systemName: "trash") }
                    }
                }
            }

            Section("2 · Contale qué comiste") {
                TextField("Ej: 2 porciones de milanesa con puré, agua", text: $text, axis: .vertical)
                    .lineLimit(2...5)
                Button {
                    analyze()
                } label: {
                    HStack {
                        if loading { ProgressView() } else { Image(systemName: "sparkles") }
                        Text(loading ? "Analizando…" : "Analizar con Claude")
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(!canAnalyze)
                if !hasKey {
                    Text("Cargá tu API key de Claude en Hoy ▸ ⚙︎ Ajustes para usar el análisis automático. También podés completar todo a mano abajo.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let errorText {
                    Text(errorText).font(.footnote).foregroundStyle(.red)
                }
            }

            Section("3 · Resultado (editable)") {
                TextField("Nombre", text: $name)
                Picker("Comida", selection: $meal) {
                    ForEach(Self.meals, id: \.self) { Text($0) }
                }
                numberRow("Calorías", "kcal", $calories)
                numberRow("Proteína", "g", $protein)
                numberRow("Carbohidratos", "g", $carbs)
                numberRow("Grasas", "g", $fat)
            }

            if let a = analysis {
                Section("Detalle de Claude") {
                    if let items = a.items {
                        ForEach(items.indices, id: \.self) { i in
                            HStack {
                                Text(items[i].name)
                                if let g = items[i].grams { Text("\(Int(g)) g").foregroundStyle(.secondary) }
                                Spacer()
                                Text("\(Int(items[i].calories ?? 0)) kcal")
                            }
                            .font(.subheadline)
                        }
                    }
                    if let c = a.confidence { Text("Confianza: \(c)").font(.footnote) }
                    if let n = a.notes, !n.isEmpty { Text(n).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle("Agregar comida")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Guardar") { save() }.disabled(!canSave) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(image: $image).ignoresSafeArea()
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    image = img
                }
            }
        }
    }

    private func numberRow(_ title: String, _ unit: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
            Text(unit).foregroundStyle(.secondary).frame(width: 34, alignment: .leading)
        }
    }

    @MainActor
    private func analyze() {
        loading = true
        errorText = nil
        let currentText = text, currentImage = image, currentModel = model
        Task {
            do {
                let r = try await ClaudeService.analyze(text: currentText, image: currentImage, model: currentModel)
                analysis = r
                viaClaude = true
                name = r.name ?? name
                calories = (r.calories ?? 0).rounded()
                protein = (r.protein_g ?? 0).rounded()
                carbs = (r.carbs_g ?? 0).rounded()
                fat = (r.fat_g ?? 0).rounded()
                notes = r.notes ?? ""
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
