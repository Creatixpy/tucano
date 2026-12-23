import Foundation

/// The exact card addressed by an action. A forwarded card can be the only part of the
/// message an admin sees, so neither the visible position nor the conversation is an address.
public enum ProposalAction: Equatable, Sendable {
    case apply(Int, instructions: String? = nil), dismiss(Int), undo(Int)
    case applyAll(draft: Bool), dismissAll(draft: Bool), undoAll
    case undoDraft

    public var method: String {
        switch self {
        case .apply: "applyProposal"
        case .dismiss: "dismissProposal"
        case .undo, .undoDraft: "undoProposal"
        case .applyAll: "applyProposals"
        case .dismissAll: "dismissProposals"
        case .undoAll: "undoProposals"
        }
    }

    public func params(_ messageId: String) -> [String: JSON] {
        var p: [String: JSON] = ["messageId": .string(messageId)]
        switch self {
        case .apply(let index, let instructions):
            p["index"] = .number(Double(index))
            if let instructions { p["instructions"] = .string(instructions.trimmingCharacters(in: .whitespacesAndNewlines)) }
        case .dismiss(let index), .undo(let index): p["index"] = .number(Double(index))
        case .applyAll(let draft), .dismissAll(let draft): p["draft"] = .bool(draft)
        case .undoDraft: p["draft"] = .bool(true)
        case .undoAll: break
        }
        return p
    }
}

extension Approval {
    public var isAccess: Bool { tool == "request_access" }
    public var isConnection: Bool { tool == "connect_account" }
    public var asksForWrite: Bool { isAccess && args["level"] == .string("read_write") }
    public var noReadOnly: Bool { asksForWrite && args["noReadOnly"] == .bool(true) }
    public var needsFullApp: Bool {
        connectorId == "cofre" || tool == "request_key" ||
        (isAccess && !asksForWrite && args["level"] != .string("read"))
    }
    public var mayRemember: Bool { !highRisk && account == nil && !isAccess && !isConnection && !needsFullApp }

    public func isOpen(at date: Date = .now) -> Bool {
        isPending && (expiresAt <= 0 || expiresAt > date.timeIntervalSince1970 * 1000)
    }

    /// The server computes the inbox with its current permissions, including delegated approvals,
    /// personal accounts, and actions the requester may allow. Old single-user servers have no inbox.
    public func canDecide(you: String?, inbox: Inbox?, at date: Date = .now) -> Bool {
        guard isOpen(at: date), account == nil || account == you else { return false }
        guard let inbox else { return you == nil }
        return inbox.approvals.contains { $0.id == id && $0.isOpen(at: date) }
    }

    public func belongs(to message: Message) -> Bool {
        guard conversationId.isEmpty || conversationId == message.conversationId else { return false }
        return messageId.isEmpty ? message.run?.approvalId == id : messageId == message.id
    }

    /// An inbox update can arrive before the approval event or after it was decided. A new
    /// snapshot may omit records after access changes. Only merge old records still present.
    public static func merged(_ current: [Approval], inbox: Inbox?, you: String?, previous: [Approval] = []) -> [Approval] {
        let old = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.isPending ? b : a })
        var byId: [String: Approval] = [:]
        var order: [String] = []
        for a in current + (inbox?.approvals ?? []) where a.account == nil || a.account == you {
            if byId[a.id] == nil { order.append(a.id) }
            if let known = byId[a.id] ?? old[a.id], known.account == a.account, !known.isPending,
               a.isPending || (known.result != nil && a.result == nil) {
                byId[a.id] = known
            } else {
                byId[a.id] = a
            }
        }
        return order.compactMap { byId[$0] }
    }

    /// Connecting an account is completed by the connector itself. It is never a manual approval.
    public func decision(approve: Bool, reason: String? = nil, always: Bool = false, askEach: Bool = false) -> [String: JSON]? {
        guard isPending, !approve || (!isConnection && !needsFullApp) else { return nil }
        var p: [String: JSON] = ["id": .string(id), "decision": .string(approve ? "approved" : "refused")]
        if approve && always && mayRemember { p["always"] = .bool(true) }
        if approve && askEach && asksForWrite { p["askEach"] = .bool(true) }
        if !approve, let reason, !reason.isEmpty { p["reason"] = .string(reason) }
        return p
    }

    public var connectionParams: [String: JSON]? {
        guard isConnection, isPending, !connectorId.isEmpty else { return nil }
        return ["id": .string(connectorId), "approval": .string(id)]
    }
}
