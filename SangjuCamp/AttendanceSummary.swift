import Foundation

extension Camp {
    var sessions: [Activity] { activities.filter { $0.targets != nil } }

    func count(_ state: CheckState, in event: Activity) -> Int {
        (event.targets ?? []).filter { self.state($0, in: event.id) == state }.count
    }

    func unresolved(in event: Activity) -> [Participant] {
        roster(for: event).filter { state($0.id, in: event.id).needsCheck }
    }

    func countsByRole(in event: Activity) -> [String] {
        let participants = roster(for: event)
        return Participant.Role.allCases.compactMap { role in
            let group = participants.filter { $0.role == role }
            guard !group.isEmpty else { return nil }
            let checked = group.filter { state($0.id, in: event.id) == .present }
            return "\(role.rawValue) \(checked.count)/\(group.count)명"
        }
    }

    func report(for event: Activity) -> String {
        let total = event.targets?.count ?? 0
        let status = closed[event.id] == nil ? "진행 중" : "마감"
        let header = ["[\(event.day) \(event.clock) \(event.title)]",
                      "\(status) · 확인 완료 \(count(.present, in: event))/\(total)명"]
        let exceptions: [String] = CheckState.allCases.compactMap { state in
            let value = count(state, in: event)
            return state == .present || value == 0 ? nil : "\(state.rawValue) \(value)명"
        }
        return (header + countsByRole(in: event) + exceptions).joined(separator: "\n")
    }
}
