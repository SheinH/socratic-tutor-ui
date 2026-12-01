import SwiftUI

@main
struct TutorPadApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            ContentView().environment(store)
        }
    }
}
