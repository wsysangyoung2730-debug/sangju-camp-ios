import Foundation

struct Participant: Codable, Identifiable {
    enum Role: String, Codable, CaseIterable {
        case student = "학생", mentor = "멘토", staff = "운영진", office = "교육청", other = "기타"
    }

    var id: String
    var name: String
    var role: Role
    var team: String?
    var school: String?
    var room: String?
    var phone: String?
    var guardian: String?
    var office: String?
    var health: String?
    var note: String?

    var subtitle: String {
        [school ?? role.rawValue, team].compactMap { $0 }.joined(separator: " · ")
    }
}

struct Activity: Codable, Identifiable {
    var id: String
    var title: String
    var time: Date
    var detail: String?
    var category: String?
    var targets: [String]?

    var day: String { formatted("M월 d일 (E)") }
    var clock: String { formatted("HH:mm") }

    private func formatted(_ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = format
        return formatter.string(from: time)
    }
}

enum CheckState: String, Codable, CaseIterable {
    case pending = "미확인", present = "확인 완료", late = "지각", absent = "불참", separate = "별도 이동"

    var needsCheck: Bool { self == .pending || self == .late }
}

struct Mark: Codable {
    let state: CheckState
    let date: Date
    let memo: String
}

enum CampError: String, LocalizedError {
    case invalid = "명단에 빈 이름, 중복 ID 또는 잘못된 출결 대상이 있습니다."
    case format = "캠프 JSON 파일의 항목과 날짜 형식을 확인해 주세요."
    case inUse = "이미 등록한 캠프가 있습니다. 기존 기록을 먼저 확인해 주세요."
    case closed = "마감한 출결입니다. 수정을 위해 마감을 해제해 주세요."
    case pending = "미확인 또는 지각 인원이 남아 있습니다."
    case storage = "저장에 실패했습니다. 저장 공간을 확인하고 다시 시도해 주세요."
    case unavailable = "캠프 데이터를 열 수 없습니다. 앱을 다시 실행해 주세요."
    var errorDescription: String? { rawValue }
}

struct Camp: Codable {
    var title: String
    var people: [Participant]
    var activities: [Activity]
    var marks: [String: [String: Mark]] = [:]
    var closed: [String: Date] = [:]
    // Optional so records saved before event notes were added still decode.
    var sessionNotes: [String: String]?

    func activities(on date: Date) -> [Activity] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return activities.filter { calendar.isDate($0.time, inSameDayAs: date) }
    }

    mutating func setSessionNote(_ note: String, for id: String) {
        var notes = sessionNotes ?? [:]
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        notes[id] = trimmed.isEmpty ? nil : trimmed
        sessionNotes = notes
    }

    // 가져온 파일에서는 명단과 일정만 받는다. 출결은 기기에서 새로 확인한다.
    private struct ImportFile: Decodable {
        let title: String
        let people: [Participant]
        let activities: [Activity]
    }

    static func read(_ data: Data) throws -> Camp {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard data.count <= 2_000_000,
              let file = try? decoder.decode(ImportFile.self, from: data) else { throw CampError.format }
        let camp = Camp(title: file.title, people: file.people,
                        activities: file.activities.sorted { $0.time < $1.time })
        try camp.validate()
        return camp
    }

    func validate() throws {
        let ids = Set(people.map(\.id))
        let valid: (String) -> Bool = { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard valid(title), !people.isEmpty, ids.count == people.count,
              people.allSatisfy({ valid($0.id) && valid($0.name) }),
              Set(activities.map(\.id)).count == activities.count else { throw CampError.invalid }
        for event in activities {
            guard valid(event.id), valid(event.title) else { throw CampError.invalid }
            if let targets = event.targets {
                guard !targets.isEmpty, Set(targets).count == targets.count,
                      Set(targets).isSubset(of: ids) else { throw CampError.invalid }
            }
        }
    }

    func roster(for event: Activity) -> [Participant] {
        let index = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        return (event.targets ?? []).compactMap { index[$0] }
    }

    func state(_ personID: String, in eventID: String) -> CheckState {
        marks[eventID]?[personID]?.state ?? .pending
    }

    mutating func record(_ state: CheckState, person: String, event: String, memo: String) throws {
        guard closed[event] == nil else { throw CampError.closed }
        guard activities.first(where: { $0.id == event })?.targets?.contains(person) == true
        else { throw CampError.invalid }
        marks[event, default: [:]][person] = Mark(state: state, date: Date(), memo: memo)
    }

    mutating func close(_ id: String) throws {
        guard let targets = activities.first(where: { $0.id == id })?.targets, !targets.isEmpty
        else { throw CampError.invalid }
        guard targets.allSatisfy({ !state($0, in: id).needsCheck }) else { throw CampError.pending }
        if closed[id] == nil { closed[id] = Date() }
    }
}
