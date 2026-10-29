import SwiftUI
import VisionKit
import AVFoundation

struct BarcodeLookupView: View {
    @Environment(\.dismiss) private var dismiss
    let demo: Bool
    let onSelect: (FoodProduct) -> Void
    @State private var code = ""
    @State private var scanning = false
    @State private var loading = false
    @State private var message: String?
    @State private var product: FoodProduct?
    @State private var lookupTask: Task<Void, Never>?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("A shortcut to your food log", systemImage: "barcode.viewfinder").font(.headline)
                    Text(demo ? "Demo mode uses a fixed, offline sample product. It does not access the network." : "Looking up a product sends only its barcode to Open Food Facts. It never sends your name, care logs, symptoms, or photos.").font(.subheadline).foregroundStyle(Theme.muted)
                    Text("A product match is not a recommendation that the food is suitable for your child.").font(.caption).foregroundStyle(Theme.muted)
                }
                Section("Food barcode") {
                    TextField("8–14 digit barcode", text: $code).keyboardType(.numberPad).accessibilityIdentifier("barcode-code")
                        .onChange(of: code) { _, _ in product = nil; message = nil }
                    if DataScannerViewController.isSupported {
                        Button("Scan with camera", systemImage: "camera") { Task { await openCamera() } }.frame(minHeight: 32).disabled(loading)
                    } else { Text("Camera scanning is unavailable on this device. Enter the code instead.").font(.caption).foregroundStyle(Theme.muted) }
                    if demo { Button("Use sample barcode") { code = "1234567890123" }.frame(minHeight: 32) }
                    Button { lookup() } label: { HStack { if loading { ProgressView() }; Text(loading ? "Looking up…" : "Look up product") }.frame(minHeight: 32) }.disabled(loading || code.isEmpty).accessibilityIdentifier("barcode-lookup")
                }
                if let product {
                    Section("Product found") {
                        Text(product.name).font(.headline).accessibilityIdentifier("barcode-result")
                        Text("Open Food Facts data can be incomplete. Check the product name before logging.").font(.caption).foregroundStyle(Theme.muted)
                        Button("Use this product") { onSelect(product); dismiss() }.frame(minHeight: 44).accessibilityIdentifier("barcode-use")
                    }
                }
                if let message { Section { Text(message).foregroundStyle(Theme.apricot).font(.subheadline) } }
                Section { Button("Type the item myself") { dismiss() }.frame(minHeight: 32) }
                if !demo { Section { Link("Open Food Facts · database license & attribution", destination: URL(string: "https://world.openfoodfacts.org/terms-of-use")!).font(.caption) } }
            }.navigationTitle("Scan food").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                .sheet(isPresented: $scanning) {
                    NavigationStack {
                        LiveBarcodeScanner { result in code = result; scanning = false } onError: { text in scanning = false; message = text }
                            .ignoresSafeArea(edges: .bottom).navigationTitle("Find the barcode").navigationBarTitleDisplayMode(.inline)
                            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scanning = false } } }
                    }
                }.onDisappear { lookupTask?.cancel() }
        }
    }
    @MainActor private func openCamera() async {
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard allowed else { message = "Camera access is off. Enable it in iOS Settings or enter the code below."; return }
        guard DataScannerViewController.isAvailable else { message = "Camera scanning is unavailable right now. Enter the code instead."; return }
        scanning = true
    }
    private func lookup() {
        lookupTask?.cancel(); product = nil; message = nil
        let value = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard OpenFoodFactsLookup.validBarcode(value) else { message = ProductLookupError.invalidBarcode.localizedDescription; return }
        loading = true
        lookupTask = Task { @MainActor in
            defer { loading = false }
            do {
                let provider: any FoodProductLookingUp = demo ? MockFoodProductLookup() : OpenFoodFactsLookup()
                let found = try await provider.lookup(barcode: value)
                guard !Task.isCancelled else { return }
                product = found
            } catch { if !Task.isCancelled { message = error.localizedDescription } }
        }
    }
}
struct LiveBarcodeScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onError: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerController { ScannerController(onCode: onCode, onError: onError) }
    func updateUIViewController(_ uiViewController: ScannerController, context: Context) {}
}
final class ScannerController: UIViewController, DataScannerViewControllerDelegate {
    private let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .code128])], qualityLevel: .balanced, recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true)
    private let onCode: (String) -> Void
    private let onError: (String) -> Void
    private var delivered = false
    init(onCode: @escaping (String) -> Void, onError: @escaping (String) -> Void) { self.onCode = onCode; self.onError = onError; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }
    override func viewDidLoad() {
        super.viewDidLoad(); scanner.delegate = self
        addChild(scanner); view.addSubview(scanner.view); scanner.view.frame = view.bounds
        scanner.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]; scanner.didMove(toParent: self)
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); do { try scanner.startScanning() } catch { onError("Camera scanning couldn’t start. Enter the code instead.") } }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); scanner.stopScanning() }
    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { handle(addedItems) }
    func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) { handle([item]) }
    func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) { onError("Camera scanning became unavailable. Enter the code instead.") }
    private func handle(_ items: [RecognizedItem]) {
        guard !delivered else { return }
        for item in items { if case .barcode(let barcode) = item, let value = barcode.payloadStringValue { delivered = true; scanner.stopScanning(); onCode(value); return } }
    }
}
