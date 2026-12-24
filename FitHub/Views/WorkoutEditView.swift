import SwiftUI
import SwiftData

/// Corregir una caminata, carrera o salida en bici.
struct WorkoutEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var kind: ActivityKind
    @State private var start: Date
    @State private var end: Date
    @State private var km: Double

    init(workout: Workout) {
        self.workout = workout
        _kind = State(initialValue: workout.kind)
        _start = State(initialValue: workout.startDate)
        _end = State(initialValue: workout.endDate)
        _km = State(initialValue: (workout.distanceMeters / 10).rounded() / 100)
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Actividad", selection: $kind) {
                    ForEach(ActivityKind.allCases) { Text($0.title).tag($0) }
                }
                DatePicker("Empezó", selection: $start, in: ...Date.now)
                DatePicker("Terminó", selection: $end, in: ...Date.now)
                HStack {
                    Text("Distancia")
                    Spacer()
                    TextField("0", value: $km, format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                    Text("km").foregroundStyle(Theme.sub)
                }
                Section {} footer: {
                    Text(end > start ? "Las calorías y el ritmo se recalculan solos." : "La hora de fin tiene que ser posterior al inicio.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Corregir actividad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(end <= start || km < 0)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        // Conserva las pausas en proporción si cambiaste el horario.
        let old = workout.endDate.timeIntervalSince(workout.startDate)
        let new = end.timeIntervalSince(start)
        if abs(old - new) >= 1 {
            workout.movingSeconds = old > 0 ? min(workout.movingSeconds / old, 1) * new : new
        }
        if abs(km * 1000 - workout.distanceMeters) > 5 {
            workout.distanceMeters = km * 1000
            workout.edited = true
        }
        workout.kindRaw = kind.rawValue
        workout.startDate = start
        workout.endDate = end
        workout.calories = LocationTracker.estimateCalories(kind: kind, distance: workout.distanceMeters,
                                                            seconds: workout.movingSeconds, weight: Profile.shared.weight)
        try? context.save()
        WidgetBridge.refresh(context: context)
        dismiss()
    }
}
