import SwiftData
import SwiftUI

@main
struct UnblankApp: App {
    private let store = AppStore.load()
    private let starterService = StarterServices.make()

    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                LibraryView()
                    .modelContainer(container)
                    .environment(\.starterService, starterService)
            case .failure(let error):
                StoreErrorView(error: error)
            }
        }
    }
}

/// Builds the SwiftData container. CloudKit sync stays off until the
/// iCloud entitlement is set up (Phase 6); the models are already compatible.
enum AppStore {
    static let schema = Schema([Piece.self, StarterQuestion.self, Snapshot.self])

    static func load(inMemory: Bool = false) -> Result<ModelContainer, Error> {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
        do {
            return .success(try ModelContainer(for: schema, configurations: [configuration]))
        } catch {
            return .failure(error)
        }
    }
}

/// Shown instead of an empty library if the store cannot open, so the app
/// never starts with a fresh store and hides the writer's existing pieces.
struct StoreErrorView: View {
    let error: Error

    var body: some View {
        ContentUnavailableView {
            Label("Your library could not open", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Nothing has been deleted. Restart the app, and if this keeps happening, contact support.")
        }
    }
}
