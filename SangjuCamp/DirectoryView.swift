import SwiftUI

private enum Grouping: String, CaseIterable {
    case team = "팀별", school = "학교별", room = "객실별", staff = "운영진"

    func section(_ person: Participant) -> String {
        switch self {
        case .team: return person.team ?? person.role.rawValue
        case .school: return person.school?.components(separatedBy: " ").first ?? person.role.rawValue
        case .room: return person.room ?? "객실 미배정"
        case .staff: return person.role.rawValue
        }
    }
}

struct DirectoryView: View {
    @Environment(CampStore.self) private var store
    @State private var mode = Grouping.team
    @State private var query = ""

    private var groups: [String: [Participant]] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let people = (store.camp?.people ?? []).filter { person in
            if mode == .staff && person.role == .student { return false }
            let fields = [person.name, person.school, person.team, person.room, person.phone, person.role.rawValue]
            return term.isEmpty || fields.compactMap { $0 }.contains { $0.localizedStandardContains(term) }
        }
        return Dictionary(grouping: people, by: mode.section)
    }

    var body: some View {
        let sections = groups
        List {
            Picker("분류", selection: $mode) {
                ForEach(Grouping.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            if sections.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            ForEach(sections.keys.sorted(), id: \.self) { key in
                let members = sections[key] ?? []
                Section("\(key) · \(members.count)명") {
                    ForEach(members) { person in
                        NavigationLink {
                            ParticipantDetail(id: person.id)
                        } label: {
                            ParticipantLabel(person: person)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if let phone = person.phone, let url = phone.callURL {
                                Link(destination: url) { Label("전화", systemImage: "phone.fill") }
                                    .tint(.green)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("명단")
        .searchable(text: $query, prompt: "이름, 학교, 객실, 전화번호")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    EmergencyContacts()
                } label: {
                    Label("비상연락망", systemImage: "phone.badge.plus")
                }
            }
        }
    }
}

struct ParticipantLabel: View {
    let person: Participant

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(person.name).foregroundStyle(.primary)
            Text(person.subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

private extension String {
    var callURL: URL? {
        let digits = filter { $0.isASCII && $0.isNumber }
        guard (7...15).contains(digits.count) else { return nil }
        return URL(string: "tel:" + (hasPrefix("+") ? "+" : "") + digits)
    }
}

struct EmergencyContacts: View {
    @Environment(CampStore.self) private var store

    var body: some View {
        List {
            ForEach(Participant.Role.allCases.filter { $0 != .student }, id: \.self) { role in
                let people = (store.camp?.people ?? []).filter { $0.role == role }
                if !people.isEmpty {
                    Section(role.rawValue) {
                        ForEach(people) { person in
                            HStack {
                                NavigationLink { ParticipantDetail(id: person.id) } label: {
                                    ParticipantLabel(person: person)
                                }
                                if let number = person.phone, let url = number.callURL {
                                    Link(destination: url) {
                                        Image(systemName: "phone.fill").frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("\(person.name)에게 전화")
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("비상연락망")
    }
}

struct ParticipantDetail: View {
    @Environment(CampStore.self) private var store
    let id: String

    var body: some View {
        if let camp = store.camp, let person = camp.people.first(where: { $0.id == id }) {
            List {
                Section {
                    LabeledContent("구분", value: person.role.rawValue)
                    if let school = person.school { LabeledContent("소속", value: school) }
                    if let team = person.team { LabeledContent("팀", value: team) }
                    if let room = person.room { LabeledContent("객실", value: room) }
                }
                Section("연락처") {
                    contact("본인", person.phone)
                    if person.role == .student {
                        contact("보호자", person.guardian)
                        contact("교무실", person.office)
                        if let team = person.team,
                           let mentor = camp.people.first(where: { $0.team == team && $0.role == .mentor }) {
                            contact("멘토 \(mentor.name)", mentor.phone)
                        }
                    }
                }
                if let health = person.health {
                    Section("건강 관련 참고사항") { Text(health) }
                }
                if let note = person.note {
                    Section("메모") { Text(note) }
                }
                Section("출결 기록") {
                    ForEach(camp.activities.filter { $0.targets?.contains(id) == true }) { item in
                        let mark = camp.marks[item.id]?[id]
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(item.title, value: (mark?.state ?? .pending).rawValue)
                            Text("\(item.day) \(item.clock)").font(.caption).foregroundStyle(.secondary)
                            if let mark {
                                Text("기록 \(mark.date.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption).foregroundStyle(.secondary)
                                if !mark.memo.isEmpty { Text(mark.memo).font(.subheadline) }
                            }
                        }
                    }
                }
            }
            .navigationTitle(person.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("편집") { EditParticipant(person: person) }
                }
            }
        }
    }

    @ViewBuilder
    private func contact(_ title: String, _ number: String?) -> some View {
        if let number, let url = number.callURL {
            Link(destination: url) {
                HStack {
                    Text(title).foregroundStyle(.primary)
                    Spacer()
                    Text(number)
                    Image(systemName: "phone")
                }
            }
        } else {
            LabeledContent(title, value: "미등록")
        }
    }
}

private struct EditParticipant: View {
    @Environment(CampStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var person: Participant

    var body: some View {
        Form {
            Section("기본 정보") {
                TextField("이름", text: $person.name)
                TextField("소속", text: field(\.school))
                TextField("팀", text: field(\.team))
                TextField("객실", text: field(\.room))
            }
            Section("연락처") {
                number("본인", \.phone)
                if person.role == .student {
                    number("보호자", \.guardian)
                    number("교무실", \.office)
                }
            }
            Section("참고사항") {
                TextField("건강 관련 참고사항", text: field(\.health), axis: .vertical)
                TextField("메모", text: field(\.note), axis: .vertical)
            }
        }
        .navigationTitle("참가자 편집")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("저장") {
                    if store.update({ camp in
                        guard let i = camp.people.firstIndex(where: { $0.id == person.id })
                        else { throw CampError.invalid }
                        camp.people[i] = person
                    }) { dismiss() }
                }
                .disabled(person.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func number(_ title: String, _ key: WritableKeyPath<Participant, String?>) -> some View {
        LabeledContent(title) {
            TextField("미등록", text: field(key)).keyboardType(.phonePad).multilineTextAlignment(.trailing)
        }
    }

    private func field(_ key: WritableKeyPath<Participant, String?>) -> Binding<String> {
        Binding(get: { person[keyPath: key] ?? "" },
                set: { person[keyPath: key] = $0.isEmpty ? nil : $0 })
    }
}
