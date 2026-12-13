import SwiftUI

private enum AttendanceFilter: String, CaseIterable {
    case all = "전체", pending = "미확인", checked = "완료", exception = "기타"

    func includes(_ state: CheckState) -> Bool {
        switch self {
        case .all: true
        case .pending: state.needsCheck
        case .checked: state == .present
        case .exception: state == .absent || state == .separate
        }
    }
}

private enum SortMode: String, CaseIterable {
    case list = "명단순", team = "팀별", room = "객실별"

    func key(_ person: Participant) -> String {
        switch self {
        case .list: "참가자"
        case .team: person.team ?? person.role.rawValue
        case .room: person.room ?? "객실 미배정"
        }
    }
}

struct AttendanceView: View {
    @Environment(CampStore.self) private var store
    @State private var sessionID = ""
    @State private var filter = AttendanceFilter.all
    @State private var sort = SortMode.list
    @State private var query = ""
    @State private var detailID: String?
    @State private var editID: String?
    @State private var feedback = 0

    var body: some View {
        Group {
            if let camp = store.camp {
                if let event = camp.sessions.first(where: { $0.id == sessionID }) {
                    checklist(camp, event)
                        .navigationDestination(item: $editID) { id in
                            if let person = camp.people.first(where: { $0.id == id }) {
                                MarkEditor(event: event, person: person, current: camp.marks[event.id]?[id])
                            }
                        }
                } else {
                    ContentUnavailableView("출결 일정이 없습니다", systemImage: "calendar",
                                           description: Text("오른쪽 위 + 버튼으로 일정을 추가하세요."))
                }
            }
        }
        .navigationTitle("출결 관리")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink {
                    SessionList(selection: $sessionID)
                } label: {
                    Label("출결 일정", systemImage: "calendar")
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Picker("정렬", selection: $sort) {
                        ForEach(SortMode.allCases, id: \.self) { Text($0.rawValue) }
                    }
                } label: { Label("명단 정렬", systemImage: "arrow.up.arrow.down") }
                NavigationLink {
                    NewSession(selection: $sessionID)
                } label: { Label("일정 추가", systemImage: "plus") }
            }
        }
        .navigationDestination(item: $detailID) { ParticipantDetail(id: $0) }
        .onAppear {
            guard sessionID.isEmpty, let camp = store.camp else { return }
            let open = camp.sessions.filter { camp.closed[$0.id] == nil }
            let nearest = open.min { abs($0.time.timeIntervalSinceNow) < abs($1.time.timeIntervalSinceNow) }
            sessionID = nearest?.id ?? camp.sessions.last?.id ?? ""
        }
        .onChange(of: sessionID) {
            filter = .all
            query = ""
            sort = .list
        }
        .sensoryFeedback(.selection, trigger: feedback)
    }

    private func checklist(_ camp: Camp, _ event: Activity) -> some View {
        let people = camp.roster(for: event)
        let checked = camp.count(.present, in: event)
        let pending = camp.unresolved(in: event).count
        let closed = camp.closed[event.id] != nil
        let visible = people.filter { person in
            filter.includes(camp.state(person.id, in: event.id)) &&
            (query.isEmpty || [person.name, person.subtitle, person.room ?? ""]
                .contains { $0.localizedStandardContains(query) })
        }
        let groups = Dictionary(grouping: visible, by: sort.key)
        return List {
            Section {
                NavigationLink {
                    SessionList(selection: $sessionID)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title).font(.headline)
                        Text("\(event.day) \(event.clock)").font(.subheadline).foregroundStyle(.secondary)
                        if let detail = event.detail {
                            Text(detail).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                NavigationLink {
                    AttendanceSummary(event: event)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(checked) / \(people.count)명").font(.title2.bold()).monospacedDigit()
                            Spacer()
                            if closed {
                                Label("마감", systemImage: "lock.fill").font(.subheadline)
                            } else if pending > 0 {
                                Text("미확인 \(pending)명").foregroundStyle(.orange)
                            } else {
                                Text("마감 가능").foregroundStyle(.green)
                            }
                        }
                        ProgressView(value: Double(checked), total: Double(people.count))
                        Text(camp.countsByRole(in: event).joined(separator: " · "))
                            .font(.footnote).foregroundStyle(.secondary)
                        Text(closed ? "결과 보기" : "집계 및 마감").foregroundStyle(.tint).font(.subheadline)
                    }
                    .padding(.vertical, 4)
                }
            }
            Picker("출결 상태", selection: $filter) {
                ForEach(AttendanceFilter.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            if visible.isEmpty {
                Text("조건에 해당하는 사람이 없습니다.").foregroundStyle(.secondary)
            }
            ForEach(groups.keys.sorted(), id: \.self) { key in
                Section("\(key) · \(groups[key]?.count ?? 0)명") {
                    ForEach(groups[key] ?? []) { person in
                        row(camp, event, person, closed: closed)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "이름, 소속, 객실 검색")
    }

    private func row(_ camp: Camp, _ event: Activity, _ person: Participant, closed: Bool) -> some View {
        let mark = camp.marks[event.id]?[person.id]
        let state = mark?.state ?? .pending
        return HStack {
            Button {
                if closed {
                    detailID = person.id
                } else if state == .absent || state == .separate {
                    editID = person.id
                } else if store.update({ current in
                    try current.record(state == .present ? .pending : .present, person: person.id,
                                       event: event.id, memo: mark?.memo ?? "")
                }) { feedback += 1 }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: state == .present ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(state == .present ? Color.accentColor : Color.secondary)
                    ParticipantLabel(person: person)
                    Spacer()
                    if state == .present, let date = mark?.date {
                        Text(date, style: .time).font(.caption).foregroundStyle(.secondary)
                    } else if state != .pending {
                        Text(state.rawValue).font(.caption).foregroundStyle(state == .late ? .orange : .secondary)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(state.rawValue)
            Button { detailID = person.id } label: {
                Image(systemName: "info.circle").frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(person.name) 연락처")
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !closed {
                Button("상태 변경", systemImage: "pencil") { editID = person.id }.tint(.blue)
            }
        }
        .contextMenu {
            Button("연락처 보기", systemImage: "person.crop.circle") { detailID = person.id }
            if !closed {
                Button("상태 및 메모", systemImage: "pencil") { editID = person.id }
            }
        }
    }
}
