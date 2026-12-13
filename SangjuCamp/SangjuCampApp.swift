import SwiftUI

@main
struct SangjuCampApp: App {
    var body: some Scene {
        WindowGroup {
            CampTabs()
        }
    }
}

struct CampTabs: View {
    var body: some View {
        TabView {
            Tab("출결 관리", systemImage: "checklist") {
                NavigationStack {
                    List {}.navigationTitle("출결 관리")
                }
            }

            Tab("명단", systemImage: "person.2") {
                NavigationStack {
                    List {}.navigationTitle("명단")
                }
            }

            Tab("캠프 정보", systemImage: "calendar") {
                NavigationStack {
                    List {}.navigationTitle("캠프 정보")
                }
            }
        }
    }
}
