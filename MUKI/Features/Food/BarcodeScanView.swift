import MUKICore
import SwiftData
import SwiftUI
import VisionKit

/// Barcode scannen → lokal oder bei Open Food Facts nachschlagen → Menge wählen.
struct BarcodeScanView: View {
    @Binding var meal: MealType
    let date: Date
    let onSaved: () -> Void

    enum Phase: Equatable {
        case scanning
        case lookingUp(String)
        case found(PersistentIdentifier)
        /// Nicht gefunden oder unvollständige Nährwerte → manuell anlegen.
        case needsDetails(barcode: String, reason: String)
        case failed(barcode: String, message: String)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.foodLookup) private var lookup
    @State private var phase: Phase = .scanning
    @State private var prefill: FoodProductData?
    @State private var manualCode = ""
    @State private var scanned = 0

    var body: some View {
        Group {
            switch phase {
            case .scanning:
                scanner
            case .lookingUp(let code):
                ProgressView("Suche \(code) …")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .found(let id):
                if let item = context.model(for: id) as? FoodItem {
                    PortionView(item: item, meal: $meal, date: date, source: .barcode, onSaved: onSaved)
                }
            case let .needsDetails(code, reason):
                FoodItemEditor(barcode: code, prefill: prefill) { item in
                    phase = .found(item.persistentModelID)
                }
                .safeAreaInset(edge: .top) {
                    Label(reason, systemImage: "info.circle")
                        .font(.footnote)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.yellow.opacity(0.15))
                }
            case let .failed(code, message):
                ContentUnavailableView {
                    Label("Suche fehlgeschlagen", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("Nochmal versuchen") { Task { await lookUp(code) } }
                        .buttonStyle(.borderedProminent)
                    Button("Selbst eintragen") {
                        prefill = nil
                        phase = .needsDetails(barcode: code, reason: "Trag die Werte von der Packung ein. Beim nächsten Scan kennt MUKI das Produkt.")
                    }
                    Button("Anderen Barcode scannen") { phase = .scanning }
                }
            }
        }
        .navigationTitle("Barcode")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact, trigger: scanned)
    }

    @ViewBuilder
    private var scanner: some View {
        VStack(spacing: 0) {
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                BarcodeScanner { code in
                    guard phase == .scanning else { return }
                    scanned += 1
                    Task { await lookUp(code) }
                }
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    Text("Halte die Kamera auf den Strichcode.")
                        .font(.callout.weight(.medium))
                        .padding(10)
                        .background(.thinMaterial, in: .capsule)
                        .padding(.top, 12)
                }
            } else {
                ContentUnavailableView(
                    "Kamera nicht verfügbar",
                    systemImage: "camera",
                    description: Text("Erlaube MUKI den Kamerazugriff in den Einstellungen – oder gib die Zahl unter dem Strichcode ein.")
                )
            }
            manualEntry
        }
    }

    private var manualEntry: some View {
        HStack {
            TextField("Zahl unter dem Strichcode", text: $manualCode)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
            Button("Suchen") { Task { await lookUp(manualCode) } }
                .buttonStyle(.bordered)
                .disabled(!OpenFoodFactsParser.isValidBarcode(manualCode))
        }
        .padding()
        .background(.bar)
    }

    private func lookUp(_ code: String) async {
        let barcode = code.trimmingCharacters(in: .whitespaces)
        guard OpenFoodFactsParser.isValidBarcode(barcode) else { return }
        // 1. Lokal (schon einmal gescannt oder selbst angelegt)
        let optionalCode: String? = barcode
        var descriptor = FetchDescriptor<FoodItem>(predicate: #Predicate { $0.barcode == optionalCode })
        descriptor.fetchLimit = 1
        if let cached = try? context.fetch(descriptor).first {
            phase = .found(cached.persistentModelID)
            return
        }
        // 2. Open Food Facts
        phase = .lookingUp(barcode)
        do {
            guard let product = try await lookup.product(barcode: barcode) else {
                prefill = nil
                phase = .needsDetails(barcode: barcode, reason: "Dieses Produkt kennt Open Food Facts noch nicht. Trag die Werte einmal von der Packung ein – beim nächsten Scan ist es gespeichert.")
                return
            }
            guard let per100g = product.per100g else {
                prefill = product
                phase = .needsDetails(barcode: barcode, reason: "Für dieses Produkt fehlen Nährwerte. Bitte von der Packung ergänzen.")
                return
            }
            let item = FoodItem(product: product, per100g: per100g)
            context.insert(item)
            try? context.save()
            phase = .found(item.persistentModelID)
        } catch {
            phase = .failed(barcode: barcode, message: error.localizedDescription)
        }
    }
}

/// VisionKit-Scanner für EAN-13/EAN-8. Meldet nur Codes mit gültiger Prüfziffer.
struct BarcodeScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.onScan = onScan
        if !controller.isScanning {
            try? controller.startScanning()
        }
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (String) -> Void

        init(onScan: @escaping (String) -> Void) {
            self.onScan = onScan
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                guard case .barcode(let barcode) = item, let value = barcode.payloadStringValue else { continue }
                guard OpenFoodFactsParser.hasValidCheckDigit(value) else { continue }
                onScan(value)
                return
            }
        }
    }
}
