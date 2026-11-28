import SwiftUI

/// Tabs, deren Inhalte in späteren Phasen folgen.
struct ComingLaterView: View {
    let title: String
    let systemImage: String
    let phase: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                title,
                systemImage: systemImage,
                description: Text("Folgt in \(phase).")
            )
            .navigationTitle(title)
        }
    }
}

#Preview {
    ComingLaterView(title: "Essen", systemImage: "fork.knife", phase: "Phase 2")
}
