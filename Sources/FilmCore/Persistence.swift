import Foundation

public struct LibraryRepository {
    public let fileURL: URL
    public init(fileURL: URL) { self.fileURL = fileURL }
    public static var standard: LibraryRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LibraryRepository(fileURL: base.appendingPathComponent("Kadr/library.json"))
    }
    public func load() throws -> LibraryDocument {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return LibraryDocument() }
        return try decode(Data(contentsOf: fileURL))
    }
    public func save(_ document: LibraryDocument) throws {
        let data = try encode(document)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
    public func encode(_ document: LibraryDocument) throws -> Data {
        _ = try document.validated()
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document)
    }
    public func decode(_ data: Data) throws -> LibraryDocument {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LibraryDocument.self, from: data).validated()
    }
    /// Import merges by movie ID. The newer personal record wins, so older backups cannot erase recent edits.
    public func merging(_ incoming: LibraryDocument, into current: LibraryDocument) throws -> LibraryDocument {
        _ = try incoming.validated()
        var byID = Dictionary(uniqueKeysWithValues: current.entries.map { ($0.id, $0) })
        for item in incoming.entries {
            if let existing = byID[item.id], existing.updatedAt > item.updatedAt { continue }
            byID[item.id] = item
        }
        return LibraryDocument(entries: byID.values.sorted { $0.addedAt > $1.addedAt }, defaultCriteria: current.defaultCriteria)
    }
}
