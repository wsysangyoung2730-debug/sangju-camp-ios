import SwiftUI

struct CampInfoView: View {
    @Environment(CampStore.self) private var store
    @State private var selection: String?

    var body: some View {
        TimelineView(.everyMinute) { context in
            schedule(at: context.date)
        }
        .navigationTitle("캠프 정보")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { DataSettings() } label: { Label("데이터 관리", systemImage: "gearshape") }
            }
        }
    }

    private func schedule(at date: Date) -> some View {
        List {
            if let camp = store.camp {
                let days = camp.activities.reduce(into: [String]()) { days, activity in
                    if !days.contains(activity.day) { days.append(activity.day) }
                }
                let today = camp.activities(on: date)
                let day = selection ?? today.first?.day ?? days.first ?? ""
                let currentID = today.last { $0.time <= date }?.id
                Section(camp.title) {
                    NavigationLink { EmergencyContacts() } label: {
                        Label("비상연락망", systemImage: "phone")
                    }
                    NavigationLink { RoomList(people: camp.people) } label: {
                        Label("객실 배정", systemImage: "bed.double")
                    }
                    ForEach(["차량 운행", "식단"], id: \.self) { category in
                        let items = camp.activities.filter { $0.category == category }
                        if !items.isEmpty {
                            NavigationLink {
                                List {
                                    ForEach(items) { item in
                                        Section(item.day) { ScheduleRow(item: item) }
                                    }
                                }
                                .navigationTitle(category)
                            } label: {
                                Label(category, systemImage: category == "식단" ? "fork.knife" : "bus")
                            }
                        }
                    }
                }
                if !days.isEmpty {
                    Section("일정표") {
                        Picker("날짜", selection: Binding(get: { day }, set: { selection = $0 })) {
                            ForEach(days, id: \.self) { Text($0) }
                        }
                        .pickerStyle(.segmented)

                        ForEach(camp.activities.filter { $0.day == day }) { item in
                            ScheduleRow(item: item, isCurrent: item.id == currentID)
                        }
                    }
                }
            }
        }
    }
}

private struct ScheduleRow: View {
    let item: Activity
    var isCurrent = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(item.clock)
                .monospacedDigit()
                .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                if let detail = item.detail {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct RoomList: View {
    let people: [Participant]

    var body: some View {
        let rooms = Dictionary(grouping: people, by: { $0.room ?? "객실 미배정" })
        List {
            ForEach(rooms.keys.sorted(), id: \.self) { name in
                let members = rooms[name] ?? []
                Section("\(name) · \(members.count)명") {
                    ForEach(members) { person in
                        NavigationLink { ParticipantDetail(id: person.id) } label: {
                            ParticipantLabel(person: person)
                        }
                    }
                }
            }
        }
        .navigationTitle("객실 배정")
    }
}
