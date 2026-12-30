import SwiftData
import SwiftUI

/// Corregir una comida ya cargada: nombre, valores, momento y día.
struct FoodEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let entry: FoodEntry
    @State private var name: String
    @State private var meal: String
    @State private var date: Date
    @State private var calories: Double
    @State private var protein: Double
    @State private var carbs: Double
    @State private var fat: Double
    @FocusState private var typing: Bool

    init(entry: FoodEntry) {
        self.entry = entry
        _name = State(initialValue: entry.name)
        _meal = State(initialValue: entry.meal)
        _date = State(initialValue: entry.date)
        _calories = State(initialValue: entry.calories)
        _protein = State(initialValue: entry.protein)
        _carbs = State(initialValue: entry.carbs)
        _fat = State(initialValue: entry.fat)
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !cleanName.isEmpty && calories > 0 && min(protein, carbs, fat) >= 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre de la comida", text: $name, axis: .vertical)
                    Picker("Momento", selection: $meal) {
                        ForEach(AddFoodView.meals, id: \.self) { Text($0).tag($0) }
                    }
                    DatePicker("Cuándo", selection: $date, in: ...Date.now)
                }
                Section {
                    row("Calorías", $calories, "kcal")
                    row("Proteína", $protein, "g")
                    row("Carbohidratos", $carbs, "g")
                    row("Grasas", $fat, "g")
                }
                Section {
                    Button("Eliminar comida", role: .destructive) {
                        dismiss()
                        entry.moveToTrash(context)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Editar comida")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Guardar") { save() }.disabled(!valid) }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { typing = false }
                }
            }
        }
    }

    private func row(_ title: String, _ value: Binding<Double>, _ unit: String) -> some View {
        HStack {
            Text(title)
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($typing)
                .accessibilityLabel(title)
            Text(unit).foregroundStyle(Theme.sub)
        }
    }

    private func save() {
        entry.name = cleanName
        entry.meal = meal
        entry.date = date
        entry.calories = calories
        entry.protein = protein
        entry.carbs = carbs
        entry.fat = fat
        try? context.save()
        WidgetBridge.refresh(context: context)
        dismiss()
    }
}

extension FoodEntry {
    @MainActor
    func moveToTrash(_ context: ModelContext) {
        Trash.remove([self], copies: [copy], text: "Comida eliminada", in: context) { WidgetBridge.refresh(context: context) }
    }
}
