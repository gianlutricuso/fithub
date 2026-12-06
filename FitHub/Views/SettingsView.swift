import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("calorieGoal") private var goal: Double = 2200
    @AppStorage("weightKg") private var weight: Double = 75
    @AppStorage("claudeModel") private var model = ClaudeService.defaultModel

    @State private var apiKey = ""
    @State private var status: String?
    @State private var testing = false
    @ObservedObject private var health = HealthService.shared
    @ObservedObject private var gym = GymMonitor.shared

    var body: some View {
        Form {
            Section("Perfil y metas") {
                HStack {
                    Text("Meta diaria")
                    Spacer()
                    TextField("2200", value: $goal, format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 80)
                    Text("kcal").foregroundStyle(.secondary)
                }
                HStack {
                    Text("Peso")
                    Spacer()
                    TextField("75", value: $weight, format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                    Text("kg").foregroundStyle(.secondary)
                }
                Text("El peso se usa para estimar las calorías que quemás.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section {
                SecureField("sk-ant-…", text: $apiKey)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Modelo", text: $model)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Guardar API key") {
                    Keychain.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: ClaudeService.keyName)
                    status = apiKey.isEmpty ? "API key borrada." : "API key guardada en el llavero del iPhone."
                }
                Button {
                    testing = true; status = nil
                    let m = model
                    Task {
                        do { try await ClaudeService.ping(model: m); status = "✅ Conexión con Claude OK." }
                        catch { status = "❌ \(error.localizedDescription)" }
                        testing = false
                    }
                } label: {
                    HStack { Text("Probar conexión"); if testing { ProgressView() } }
                }
                .disabled(testing)
                if let status { Text(status).font(.footnote) }
            } header: {
                Text("Claude (análisis de comidas)")
            } footer: {
                Text("Conseguí tu clave en console.anthropic.com. Se guarda cifrada en el llavero (Keychain) y solo se envía a api.anthropic.com. Cada análisis consume créditos de tu cuenta.")
            }

            Section("Permisos") {
                Button("Conectar Apple Salud") { Task { await health.requestAuthorization() } }
                Button("Activar notificaciones y detección de gimnasio") { gym.enableAutoDetection() }
                Button("Abrir Ajustes de iOS") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
        }
        .navigationTitle("Ajustes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        .onAppear { apiKey = Keychain.get(ClaudeService.keyName) ?? "" }
    }
}
