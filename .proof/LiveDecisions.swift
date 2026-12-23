import Foundation
import Testing
@testable import TucanoCore

@Suite("End-to-end iPhone decisions against a disposable workspace")
struct LiveDecisions {
    @Test func review() async throws {
        let pairing = try #require(Pairing.parse(ProcessInfo.processInfo.environment["TUCANO_TEST_LINK"] ?? ""))
        let link = Link(origin: pairing.origin, token: try #require(pairing.token), pin: pairing.pin)
        var events = await link.incoming().makeAsyncIterator()
        guard case .hello = await events.next() else { Issue.record("no hello"); return }
        let snapshot = try await link.call("snapshot", as: Snapshot.self)
        let message = try #require(snapshot.messages.first { $0.id == "m-channel" })
        let channel = try #require(message.run?.proposals.first)
        #expect(channel.kind == .channel && channel.pending)
        let apply = ProposalAction.apply(0)
        try await link.call(apply.method, apply.params(message.id))
        let applied = try await link.call("snapshot", as: Snapshot.self)
        #expect(applied.conversations.contains { $0.name == "release" })
        let card = try #require(applied.messages.first { $0.id == message.id }?.run?.proposals.first)
        #expect(card.state == "applied")
        #expect(card.canUndo(admin: true))
        let undo = ProposalAction.undo(0)
        try await link.call(undo.method, undo.params(message.id))
        let undone = try await link.call("snapshot", as: Snapshot.self)
        #expect(!undone.conversations.contains { $0.name == "release" })
        #expect(undone.messages.first { $0.id == message.id }?.run?.proposals.first?.state == "undone")
        let permission = try #require(undone.approvals.first { $0.id == "permission" })
        #expect(permission.canDecide(you: undone.you, inbox: undone.inbox))
        let decision = try #require(permission.decision(approve: true, askEach: true))
        try await link.call("decideApproval", decision)
        try await Task.sleep(for: .seconds(1))
        let final = try await link.call("snapshot", as: Snapshot.self)
        #expect(final.approvals.first { $0.id == "permission" }?.state == "approved")
        #expect(final.agents.first { $0.id == permission.agentId }?.raw["askFirst"]?.plain?.contains("issues") == true)
        await link.stop()
    }
}
