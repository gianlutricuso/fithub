import SwiftUI
import AVFoundation

/// Escanea el código de barras de un producto y trae sus valores de Open Food Facts (base abierta y gratuita).
struct BarcodeView: View {
    @Environment(\.dismiss) private var dismiss
    let use: (_ name: String, _ grams: Double, _ kcal: Double, _ protein: Double, _ carbs: Double, _ fat: Double) -> Void

    @State private var product: Product?
    @State private var grams: Double = 100
    @State private var loading = false
    @State private var typed = ""
    @State private var message: String?
    @State private var denied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let product { result(product) } else { scanner }
                    if let message {
                        Text(message).font(.system(size: 14)).foregroundStyle(Theme.orange).multilineTextAlignment(.center)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle("Código de barras")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .task { denied = !(await AVCaptureDevice.requestAccess(for: .video)) }
        }
        .foregroundStyle(Theme.text)
    }

    @ViewBuilder private var scanner: some View {
        if denied {
            Text("Falta el permiso de la cámara. Activalo en Ajustes o escribí el número.")
                .font(.system(size: 14)).foregroundStyle(Theme.sub).multilineTextAlignment(.center).glass()
        } else {
            ScannerCamera { code in if !loading { look(code) } }
                .frame(height: 260)
                .mapFrame()
                .overlay { if loading { ProgressView().controlSize(.large) } }
            Text("Apuntá al código de barras del paquete").font(.system(size: 14)).foregroundStyle(Theme.sub)
        }
        HStack(spacing: 10) {
            TextField("O escribí el número", text: $typed).keyboardType(.numberPad)
                .padding(12).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Button("Buscar") { look(typed) }
                .font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.green)
                .disabled(loading || typed.filter(\.isNumber).count < 8)
        }
    }

    private func result(_ p: Product) -> some View {
        let a = p.amounts(grams: grams)
        return VStack(spacing: 14) {
            Text(p.name).font(.system(size: 18, weight: .bold)).multilineTextAlignment(.center)
            HStack {
                Text("Cantidad")
                Spacer()
                TextField("0", value: $grams, format: .number).keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing).frame(width: 80).font(.system(size: 20, weight: .bold))
                Text("g o ml").foregroundStyle(Theme.sub)
            }
            if let s = p.serving {
                Button("Una porción (\(s.formatted()) g)") { grams = s }.buttonStyle(TintButtonStyle())
            }
            Text(verbatim: "\(Int(a.kcal)) kcal").font(.system(size: 40, weight: .heavy))
            Text(verbatim: "Proteína \(Int(a.protein)) g · Carbos \(Int(a.carbs)) g · Grasas \(Int(a.fat)) g")
                .font(.system(size: 14)).foregroundStyle(Theme.sub)
            Button("Usar estos valores") {
                use(p.name, grams, a.kcal, a.protein, a.carbs, a.fat)
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(grams <= 0)
            Button("Escanear otro") { product = nil }.font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.sub)
            Text("Datos de Open Food Facts, cargados por usuarios. Comparalos con la etiqueta.")
                .font(.system(size: 12)).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
        }
        .glass()
    }

    @MainActor
    private func look(_ raw: String) {
        let code = raw.filter { $0.isASCII && $0.isNumber }
        guard code.count >= 8,
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,product_name_es,brands,serving_quantity,nutriments")
        else { return }
        loading = true
        message = nil
        Task {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.setValue("FitHub/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
            do {
                let (data, _) = try await URLSession.shared.data(for: request)
                if let found = Product.parse(data) {
                    product = found
                    grams = found.serving ?? 100
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else {
                    message = "No encontré el \(code) con sus calorías. Probá sacándole una foto a la etiqueta."
                }
            } catch {
                message = "No se pudo buscar. Revisá tu internet."
            }
            loading = false
        }
    }
}

private struct ScannerCamera: UIViewControllerRepresentable {
    let found: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerController { ScannerController(found: found) }
    func updateUIViewController(_ vc: ScannerController, context: Context) { vc.found = found }
}

private final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var found: (String) -> Void
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "fithub.scanner")
    private var preview: AVCaptureVideoPreviewLayer?
    private var last = ""
    private var lastTime = Date.distantPast

    init(found: @escaping (String) -> Void) {
        self.found = found
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.ean13, .ean8, .upce].filter { output.availableMetadataObjectTypes.contains($0) }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let s = session
        queue.async { if !s.isRunning { s.startRunning() } }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let s = session
        queue.async { if s.isRunning { s.stopRunning() } }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue,
              code != last || Date().timeIntervalSince(lastTime) > 5 else { return }
        last = code
        lastTime = Date()
        found(code)
    }
}
