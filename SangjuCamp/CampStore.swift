import Foundation
import SwiftData

// 한 캠프의 소규모 명단과 출결을 한 번의 저장으로 확정한다.
@Model
final class CampArchive {
    var contents: Data
    init(contents: Data) { self.contents = contents }
}

@MainActor
@Observable
final class CampStore {
    private let container: ModelContainer
    private var archive: CampArchive?
    private(set) var camp: Camp?
    var errorMessage: String?

    init() throws {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory,
                                                  in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Camp", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try folder.setResourceValues(attributes)
        let config = ModelConfiguration(url: folder.appendingPathComponent("Camp.store"),
                                        cloudKitDatabase: .none)
        container = try ModelContainer(for: CampArchive.self, configurations: config)
        let context = container.mainContext
        context.autosaveEnabled = false
        if let saved = try context.fetch(FetchDescriptor<CampArchive>()).first {
            let decoded = try JSONDecoder().decode(Camp.self, from: saved.contents)
            try decoded.validate()
            archive = saved
            camp = decoded
        }
    }

    func load(_ url: URL) throws {
        guard camp == nil else { throw CampError.inUse }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let imported = try Camp.read(handle.read(upToCount: 2_000_001) ?? Data())
        try save(imported)
    }

    @discardableResult
    func update(_ edit: (inout Camp) throws -> Void) -> Bool {
        guard var next = camp else { return false }
        do {
            try edit(&next)
            try next.validate()
            try save(next)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func save(_ value: Camp?) throws {
        let context = container.mainContext
        var updated = archive
        do {
            if let value {
                let data = try JSONEncoder().encode(value)
                if let archive {
                    archive.contents = data
                } else {
                    let record = CampArchive(contents: data)
                    context.insert(record)
                    updated = record
                }
            } else if let archive {
                context.delete(archive)
                updated = nil
            }
            try context.save()
            archive = updated
            camp = value
        } catch {
            context.rollback()
            throw CampError.storage
        }
    }

    func removeCamp() {
        do { try save(nil) }
        catch { errorMessage = error.localizedDescription }
    }
}
