import SwiftUI
import LocalAuthentication
import UniformTypeIdentifiers

@main
struct SangjuCampApp: App {
    var body: some Scene {
        WindowGroup { CampRoot() }
    }
}

struct CampRoot: View {
    @Environment(\.scenePhase) private var phase
    @State private var store: CampStore?
    @State private var failed = false
    @State private var unlocked = false
    @State private var authenticating = false
    @State private var reason: String?

    var body: some View {
        Group {
            if failed {
                ContentUnavailableView("저장소를 열 수 없습니다", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("기기 잠금을 해제하고 앱을 다시 실행해 주세요."))
            } else if let store {
                if store.camp == nil {
                    ImportView().environment(store)
                } else if unlocked {
                    CampTabs().environment(store)
                } else {
                    ContentUnavailableView {
                        Label("캠프 잠금", systemImage: "lock")
                    } description: {
                        Text(reason ?? "참가자 정보 확인을 위해 인증해 주세요.")
                    } actions: {
                        Button("잠금 해제") { Task { await authenticate() } }
                            .disabled(authenticating)
                    }
                    .task { await authenticate() }
                }
            } else {
                ProgressView().task {
                    do { store = try CampStore() }
                    catch { failed = true }
                }
            }
        }
        .onChange(of: phase) { _, current in
            if current == .background { unlocked = false }
        }
        .overlay {
            if phase != .active {
                Color(uiColor: .systemBackground).ignoresSafeArea()
                    .overlay { Image(systemName: "lock.fill").font(.largeTitle) }
            }
        }
    }

    private func authenticate() async {
        guard !authenticating, phase != .background else { return }
        authenticating = true
        defer { authenticating = false }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            #if targetEnvironment(simulator)
            unlocked = true
            #else
            reason = "iPhone 설정에서 기기 암호를 설정해 주세요."
            #endif
            return
        }
        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                           localizedReason: "캠프 명단과 출결 기록 확인")
            unlocked = success && phase != .background
        } catch {
            reason = "기기 인증을 다시 시도해 주세요."
        }
    }
}

struct CampTabs: View {
    @Environment(CampStore.self) private var store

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
                NavigationStack { DataSettings() }
            }
        }
        .alert("변경을 저장하지 못했습니다", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) { Button("확인") {} } message: { Text(store.errorMessage ?? "") }
    }
}

struct ImportView: View {
    @Environment(CampStore.self) private var store
    @State private var selecting = false
    @State private var importError: String?


    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("캠프 명단 가져오기", systemImage: "person.2")
            } description: {
                Text("파일 앱에서 참가자와 일정이 담긴 캠프 JSON 파일을 선택하세요.")
            } actions: {
                Button("파일 선택", systemImage: "folder") { selecting = true }
                    .buttonStyle(.borderedProminent)
            }
            .navigationTitle("상주캠프")
            .fileImporter(isPresented: $selecting, allowedContentTypes: [.json]) { result in
                do {
                    #if !targetEnvironment(simulator)
                    guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
                        importError = "가져오기 전에 iPhone 설정에서 기기 암호를 설정해 주세요."
                        return
                    }
                    #endif
                    try store.load(result.get())
                } catch let issue as CampError {
                    importError = issue.localizedDescription
                } catch {
                    importError = "파일을 열 수 없습니다. 아이폰에 저장한 파일을 선택해 주세요."
                }
            }
            .alert("가져오기 실패", isPresented: Binding(
                get: { importError != nil }, set: { if !$0 { importError = nil } }
            )) { Button("확인") {} } message: { Text(importError ?? "") }
        }
    }
}

struct DataSettings: View {
    @Environment(CampStore.self) private var store
    @State private var confirm = false

    var body: some View {
        Form {
            if let camp = store.camp {
                Section("기기 내 데이터") {
                    LabeledContent("캠프", value: camp.title)
                    LabeledContent("명단", value: "\(camp.people.count)명")
                    LabeledContent("마감한 출결", value: "\(camp.closed.count)건")
                }
                Section {
                    Button("캠프 데이터 삭제", role: .destructive) { confirm = true }
                } footer: {
                    Text("이 기기에 저장된 명단과 출결 기록을 삭제합니다. 파일 앱에 있는 원본은 별도로 관리하세요.")
                }
            }
        }
        .navigationTitle("데이터 관리")
        .alert("모든 명단과 출결 기록을 삭제할까요?", isPresented: $confirm) {
            Button("취소", role: .cancel) {}
            Button("삭제", role: .destructive) { store.removeCamp() }
        } message: { Text("삭제한 출결 기록은 복구할 수 없습니다.") }
    }
}
