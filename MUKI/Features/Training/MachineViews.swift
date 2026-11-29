import MUKICore
import SwiftData
import SwiftUI

/// Geräte im Studio verwalten.
struct MachineListView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Machine> { !$0.isArchived }, sort: \Machine.name) private var machines: [Machine]
    @State private var creating = false

    var body: some View {
        List {
            if machines.isEmpty {
                ContentUnavailableView(
                    "Noch keine Geräte",
                    systemImage: "gearshape.2",
                    description: Text("Leg die Geräte deines Studios an, z. B. „Matrix Brustpresse“ oder „Kabelturm links“. So vergleicht MUKI nur Werte vom selben Gerät.")
                )
            }
            ForEach(machines) { machine in
                NavigationLink {
                    MachineEditor(machine: machine) { _ in }
                } label: {
                    MachineRow(machine: machine)
                }
            }
            .onDelete { offsets in
                // Archivieren statt löschen: der Verlauf bleibt erhalten.
                for index in offsets { machines[index].isArchived = true }
                try? context.save()
            }
        }
        .navigationTitle("Geräte")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Gerät hinzufügen", systemImage: "plus") { creating = true }
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { MachineEditor(machine: nil) { _ in creating = false } }
        }
    }
}

/// Gerät anlegen/bearbeiten. Nur Name ist Pflicht, alles andere hat sinnvolle Standardwerte.
struct MachineEditor: View {
    var machine: Machine?
    var suggestedKind: MachineKind = .selectorized
    let onSave: (Machine) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var manufacturer: MachineManufacturer = .other
    @State private var customManufacturer = ""
    @State private var name = ""
    @State private var kind: MachineKind = .selectorized
    @State private var ratio: Double = 1
    @State private var baseResistance: Double?
    @State private var step: Double?
    @State private var note = ""
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                Picker("Hersteller", selection: $manufacturer) {
                    ForEach(MachineManufacturer.allCases) { Text($0.displayName).tag($0) }
                }
                if manufacturer == .other {
                    TextField("Hersteller (optional)", text: $customManufacturer)
                }
                TextField("Name, z. B. Brustpresse oder Kabelturm links", text: $name)
            } footer: {
                Text("Der Name steht oft auf dem Gerät oder dem Typenschild.")
            }

            Section("Art des Geräts") {
                Picker("Art", selection: $kind) {
                    ForEach(MachineKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                Text(kind.detail).font(.footnote).foregroundStyle(.secondary)
            }

            if kind == .cable {
                Section {
                    Picker("Übersetzung", selection: $ratio) {
                        Text("1:1 – fühlt sich an wie angezeigt").tag(1.0)
                        Text("2:1 – fühlt sich halb so schwer an").tag(2.0)
                        Text("4:1 – fühlt sich ein Viertel so schwer an").tag(4.0)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Wie schwer fühlt sich der Kabelzug an?")
                } footer: {
                    Text("Viele Kabeltürme haben Umlenkrollen: 40 kg auf dem Block fühlen sich dann wie 20 kg an. Manche Hersteller drucken schon das echte Gewicht auf. Unsicher? Lass 1:1 – für deinen Fortschritt am selben Gerät spielt es keine Rolle.")
                }
            }

            Section {
                optionalNumber("Kleinste Gewichtsstufe", value: $step)
                if kind == .plateLoaded || kind == .smith {
                    optionalNumber("Leergewicht (Schlitten/Stange)", value: $baseResistance)
                }
            } header: {
                Text("Optional")
            } footer: {
                Text("Gewichtsstufe: z. B. 5 kg, wenn der Block in 5-kg-Schritten geht. Dann schlägt MUKI nur Gewichte vor, die du auch einstellen kannst.")
            }

            Section("Notiz") {
                TextField("z. B. hinten links, Stift klemmt", text: $note, axis: .vertical)
            }
        }
        .navigationTitle(machine == nil ? "Neues Gerät" : "Gerät")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if machine == nil {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear(perform: load)
    }

    private func optionalNumber(_ title: String, value: Binding<Double?>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField("–", value: value, format: .number.precision(.fractionLength(0...2)).locale(Fmt.locale))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 80)
                Text("kg").foregroundStyle(.secondary)
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let machine else {
            kind = suggestedKind
            return
        }
        manufacturer = machine.manufacturer
        customManufacturer = machine.customManufacturer ?? ""
        name = machine.name
        kind = machine.kind
        ratio = [1.0, 2.0, 4.0].contains(machine.ratio) ? machine.ratio : 1
        baseResistance = machine.baseResistanceKg > 0 ? machine.baseResistanceKg : nil
        step = machine.stepKg
        note = machine.note
    }

    private func save() {
        let target = machine ?? Machine(manufacturer: manufacturer, name: "", kind: kind)
        if machine == nil { context.insert(target) }
        target.manufacturer = manufacturer
        target.customManufacturer = manufacturer == .other && !customManufacturer.isEmpty ? customManufacturer : nil
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.kind = kind
        target.ratio = kind == .cable ? ratio : 1
        target.baseResistanceKg = max(0, baseResistance ?? 0)
        target.stepKg = step.flatMap { $0 > 0 ? $0 : nil }
        target.note = note
        try? context.save()
        onSave(target)
        if machine != nil { dismiss() }
    }
}

#Preview {
    NavigationStack { MachineListView() }
        .modelContainer(PreviewData.container)
}
