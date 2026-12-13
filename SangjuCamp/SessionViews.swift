import SwiftUI

struct SessionList: View {
    @Environment(CampStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String

    var body: some View {
        List {
            if let camp = store.camp {
                ForEach(camp.sessions) { item in
                    Button {
                        selection = item.id
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(item.day) \(item.clock)").font(.caption).foregroundStyle(.secondary)
                                Text(item.title).foregroundStyle(.primary)
                                let count = camp.count(.present, in: item)
                                Text("\(count)/\(item.targets?.count ?? 0)명 · \(camp.closed[item.id] == nil ? "미마감" : "마감")")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selection == item.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("출결 일정")
    }
}

struct NewSession: View {
    @Environment(CampStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String
    @State private var title = ""
    @State private var time = Date()
    @State private var targets: Set<String> = []

    var body: some View {
        Form {
            Section {
                TextField("일정 이름", text: $title)
                DatePicker("일시", selection: $time)
            }
            if let people = store.camp?.people {
                Section("출결 대상 \(targets.count)명") {
                    Menu("대상 선택") {
                        Button("학생 전체") { targets = Set(people.filter { $0.role == .student }.map(\.id)) }
                        Button("모두 선택") { targets = Set(people.map(\.id)) }
                        Button("선택 해제") { targets.removeAll() }
                    }
                    ForEach(people) { person in
                        Button {
                            if targets.contains(person.id) { targets.remove(person.id) }
                            else { targets.insert(person.id) }
                        } label: {
                            HStack {
                                ParticipantLabel(person: person)
                                Spacer()
                                if targets.contains(person.id) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(targets.contains(person.id) ? .isSelected : [])
                    }
                }
            }
        }
        .navigationTitle("출결 일정 추가")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("추가") {
                    let id = UUID().uuidString
                    if store.update({ camp in
                        let ordered = camp.people.map(\.id).filter { targets.contains($0) }
                        camp.activities.append(Activity(id: id, title: title, time: time, targets: ordered))
                        camp.activities.sort { $0.time < $1.time }
                    }) {
                        selection = id
                        dismiss()
                    }
                }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || targets.isEmpty)
            }
        }
    }
}

struct MarkEditor: View {
    @Environment(CampStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let event: Activity
    let person: Participant
    @State private var status: CheckState
    @State private var memo: String

    init(event: Activity, person: Participant, current: Mark?) {
        self.event = event
        self.person = person
        _status = State(initialValue: current?.state ?? .pending)
        _memo = State(initialValue: current?.memo ?? "")
    }

    var body: some View {
        Form {
            Section(event.title) {
                Picker("상태", selection: $status) {
                    ForEach(CheckState.allCases, id: \.self) { Text($0.rawValue) }
                }.pickerStyle(.inline)
            }
            Section("메모") {
                TextField("지각, 조퇴 또는 별도 이동 사유", text: $memo, axis: .vertical)
            }
        }
        .navigationTitle(person.name)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("저장") {
                    if store.update({ try $0.record(status, person: person.id, event: event.id, memo: memo) }) {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct AttendanceSummary: View {
    @Environment(CampStore.self) private var store
    let event: Activity
    @State private var confirm = false
    @State private var copied = false
    @State private var sessionNote = ""

    var body: some View {
        List {
            if let camp = store.camp {
                let pending = camp.unresolved(in: event)
                let closed = camp.closed[event.id] != nil
                Section(event.title) {
                    ForEach(CheckState.allCases, id: \.self) { state in
                        LabeledContent(state.rawValue, value: "\(camp.count(state, in: event))명")
                    }
                    if let date = camp.closed[event.id] {
                        LabeledContent("마감 시각", value: date.formatted(date: .abbreviated, time: .shortened))
                    }
                }
                if !pending.isEmpty {
                    Section("확인이 필요한 인원") {
                        ForEach(pending) { person in
                            NavigationLink {
                                ParticipantDetail(id: person.id)
                            } label: {
                                ParticipantLabel(person: person)
                            }
                        }
                    }
                }
                Section("회차 메모") {
                    TextField("특이사항을 입력하세요", text: $sessionNote, axis: .vertical)
                        .lineLimit(2...5)
                    Button("메모 저장") {
                        if store.update({ $0.setSessionNote(sessionNote, for: event.id) }) {
                            sessionNote = store.camp?.sessionNotes?[event.id] ?? ""
                        }
                    }
                    .disabled(sessionNote.trimmingCharacters(in: .whitespacesAndNewlines)
                              == (camp.sessionNotes?[event.id] ?? ""))
                }
                Section("인원 보고") {
                    Text(camp.report(for: event))
                    Button(copied ? "복사 완료" : "인원 현황 복사", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = camp.report(for: event)
                        copied = true
                    }
                }
                Section {
                    Button(closed ? "마감 해제" : "출결 마감") { confirm = true }
                        .disabled(!pending.isEmpty)
                } footer: {
                    if !pending.isEmpty { Text("미확인과 지각 인원을 확인한 뒤 마감할 수 있습니다.") }
                }
                .confirmationDialog(closed ? "출결을 다시 수정할까요?" : "출결을 마감할까요?",
                                    isPresented: $confirm, titleVisibility: .visible) {
                    Button(closed ? "마감 해제" : "마감") {
                        store.update { current in
                            if closed { current.closed[event.id] = nil }
                            else { try current.close(event.id) }
                        }
                        copied = false
                    }
                    Button("취소", role: .cancel) {}
                }
            }
        }
        .navigationTitle("출결 집계")
        .task(id: event.id) {
            sessionNote = store.camp?.sessionNotes?[event.id] ?? ""
        }
    }
}
