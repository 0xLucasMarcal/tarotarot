import Foundation
import Testing
@testable import TarotCore

@Suite("Reading history")
struct ReadingTests {
    /// One row in the shape PostgREST returns for `Reading.serverColumns`.
    private func row(id: UUID, createdAt: String) throws -> Reading {
        let json = """
        {"id":"\(id.uuidString.lowercased())","spread":"one_card","question":null,"title":"T","summary":"S",
         "synthesis":"Y","reflection_question":"Q","closing":"C","credits_charged":1,"created_at":"\(createdAt)",
         "cards":[{"card_id":"major-17-star","card":"major-17-star","position":0,"position_label":"Guidance",
                   "orientation":"upright","interpretation":"I"}]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Reading.self, from: Data(json.utf8))
    }

    @Test("Server row decodes")
    func decodes() throws {
        let reading = try row(id: UUID(), createdAt: "2026-12-20T10:00:00Z")
        #expect(reading.cards.first?.cardID == "major-17-star")
        #expect(reading.question == nil)
    }

    @Test("Merge keeps local-only readings, drops duplicates, sorts newest first")
    func merges() throws {
        let old = try row(id: UUID(), createdAt: "2026-12-20T10:00:00Z")
        let mid = try row(id: UUID(), createdAt: "2026-12-21T10:00:00Z")
        let new = try row(id: UUID(), createdAt: "2026-12-22T10:00:00Z")
        #expect(Reading.merge(server: [mid, old], local: [new, mid]).map(\.id) == [new.id, mid.id, old.id])
    }

    @Test("Day follows the given time zone")
    func dayInTimezone() throws {
        let date = try Date("2026-12-23T01:30:00Z", strategy: .iso8601)
        #expect(date.day(in: "UTC") == "2026-12-23")
        #expect(date.day(in: "America/Sao_Paulo") == "2026-12-22")
    }
}
