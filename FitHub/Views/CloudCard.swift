import SwiftUI
import SwiftData

/// Tarjeta de la cuenta: crear, ingresar y respaldar.
struct CloudCard: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var backup = Backup.shared
    @State private var email = ""
    @State private var password = ""
    @State private var deletePassword = ""
    @State private var askDelete = false
    @State private var widgetCode = ""
    @State private var linked = false

    var body: some View {
        VStack(spacing: 12) {
            if let mail = backup.email { signedIn(mail) } else { signedOut }
            if let message = backup.message {
                Text(message)
                    .font(.system(size: 13)).foregroundStyle(Theme.orange)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glass()
        .disabled(backup.busy)
        .opacity(backup.busy ? 0.6 : 1)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: backup.email)
        .alert("Borrar cuenta", isPresented: $askDelete) {
            SecureField("Tu contraseña", text: $deletePassword)
            Button("Borrar", role: .destructive) {
                let p = deletePassword
                deletePassword = ""
                Task { await backup.deleteAccount(password: p, context: context) }
            }
            Button("Cancelar", role: .cancel) { deletePassword = "" }
        } message: {
            Text("Se borra el respaldo de la nube. Los datos de este iPhone no se tocan.")
        }
    }

    @ViewBuilder private var signedOut: some View {
        Text("Guardá tus datos en la nube para no perderlos si borrás la app o cambiás de iPhone.")
            .font(.system(size: 13)).foregroundStyle(Theme.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        field {
            TextField("Email", text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        field {
            SecureField("Contraseña (8 o más)", text: $password)
                .textContentType(.password)
        }
        HStack(spacing: 10) {
            Button("Ingresar") { submit(create: false) }.buttonStyle(TintButtonStyle())
            Button("Crear cuenta") { submit(create: true) }.buttonStyle(PrimaryButtonStyle())
        }
        Text("Anotá la contraseña: si la olvidás no se puede recuperar.")
            .font(.system(size: 12)).foregroundStyle(Theme.faint)
    }

    @ViewBuilder private func signedIn(_ mail: String) -> some View {
        SettingRow(icon: "user", color: Theme.green, chip: true, title: mail, detail: status) {
            EmptyView()
        }
        Button(backup.busy ? "Respaldando…" : "Respaldar ahora") {
            Task { await backup.backUpNow(context: context) }
        }
        .buttonStyle(TintButtonStyle(color: Theme.green))
        Text("Widgets: agregá el de calorías en la pantalla de inicio y escribí acá el código que muestra.")
            .font(.system(size: 13)).foregroundStyle(Theme.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        field {
            TextField("Código del widget", text: $widgetCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
        }
        Button(linked ? "Widgets vinculados" : "Vincular widgets") {
            Task {
                let ok = await backup.linkWidget(widgetCode, context: context)
                withAnimation { linked = ok }
                if ok { widgetCode = "" }
            }
        }
        .buttonStyle(TintButtonStyle())
        HStack(spacing: 10) {
            Button("Cerrar sesión") { Task { await backup.signOut() } }
                .buttonStyle(TintButtonStyle())
            Button("Borrar cuenta") { askDelete = true }
                .buttonStyle(TintButtonStyle(color: Theme.pink))
        }
        Text("Se guarda solo al salir de la app. Las fotos de comida quedan solo en el iPhone.")
            .font(.system(size: 12)).foregroundStyle(Theme.faint)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var status: String {
        guard let date = backup.lastBackup else { return "Todavía sin respaldo" }
        return "Respaldado: \(Fmt.day(date).lowercased()) \(Fmt.clock(date))"
    }

    private func submit(create: Bool) {
        let mail = email, pass = password
        Task {
            await backup.signIn(email: mail, password: pass, create: create, context: context)
            if backup.email != nil { password = "" }
        }
    }

    private func field<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .font(.system(size: 16))
            .padding(.horizontal, 14).padding(.vertical, 13)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
