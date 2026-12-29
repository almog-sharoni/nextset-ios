import Foundation
import LiftData
import SwiftData
import Testing

/// Proves that SwiftData works in CI: the `@Model` macro compiled, an in-memory container can be created
/// inside the app process, and a row survives a save and fetch round trip.
///
/// These tests use the placeholder model `SchemaProbe`; replace them together with it.
@MainActor
@Suite("SwiftData container (placeholder model)")
struct LiftDataProbeTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("An in-memory container can be created")
    func createsInMemoryContainer() throws {
        let container = try ModelContainerFactory.make(inMemory: true, cloudSync: false)
        #expect(!container.schema.entities.isEmpty)
        #expect(container.configurations.allSatisfy { $0.isStoredInMemoryOnly })
    }

    @Test("A row is saved and fetched back")
    func savesAndFetches() throws {
        let container = try ModelContainerFactory.make(inMemory: true, cloudSync: false)
        let context = ModelContext(container)
        let id = UUID()
        context.insert(SchemaProbe(uuid: id, updatedAt: fixedDate, note: "first"))
        context.insert(SchemaProbe(updatedAt: fixedDate, note: "second"))
        try context.save()

        let rows = try ModelContext(container).fetch(
            FetchDescriptor<SchemaProbe>(sortBy: [SortDescriptor(\.note)])
        )
        #expect(rows.map(\.note) == ["first", "second"])
        #expect(rows.first?.uuid == id)
        #expect(rows.first?.updatedAt == fixedDate)
    }

    @Test("Two in-memory containers do not share rows")
    func containersAreIsolated() throws {
        let first = try ModelContainerFactory.make(inMemory: true, cloudSync: false)
        let second = try ModelContainerFactory.make(inMemory: true, cloudSync: false)
        let context = ModelContext(first)
        context.insert(SchemaProbe(updatedAt: fixedDate, note: "only in the first"))
        try context.save()

        let countInFirst = try ModelContext(first).fetchCount(FetchDescriptor<SchemaProbe>())
        let countInSecond = try ModelContext(second).fetchCount(FetchDescriptor<SchemaProbe>())
        #expect(countInFirst == 1)
        #expect(countInSecond == 0)
    }

    @Test("In-memory containers ignore the cloud switch")
    func inMemoryIgnoresCloudSync() throws {
        let container = try ModelContainerFactory.make(inMemory: true, cloudSync: true)
        #expect(container.configurations.allSatisfy { $0.isStoredInMemoryOnly })
    }

    @Test("Without an App Group the store goes to Application Support")
    func storeURLFallsBackToApplicationSupport() throws {
        let url = try ModelContainerFactory.storeURL(appGroupIdentifier: nil)
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        #expect(url.lastPathComponent == ModelContainerFactory.storeFileName)
        #expect(url.deletingLastPathComponent().standardizedFileURL.path == support.standardizedFileURL.path)
    }
}
