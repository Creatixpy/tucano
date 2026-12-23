import SwiftUI
import TucanoCore

/// The server sends an admin this one card. Never fetch the member's message or use a batch RPC here.
struct ForwardedCard: View {
    let item: InboxProposal
    @Environment(Store.self) private var store

    var body: some View {
        if store.isAdmin {
            VStack(alignment: .leading, spacing: 8) {
                Label("a pedido de \(store.name(ofPerson: item.by))", systemImage: "person.crop.circle.badge.checkmark")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
                if let proposal = item.proposal {
                    ProposalCard(messageId: item.messageId, index: item.index, proposal: proposal)
                } else { FullAppDecision() }
            }
        }
    }
}

/// Keep the cards and their outcomes under the reply. The server creates dependencies first in a batch.
struct ProposalGroup: View {
    let message: Message
    let run: Run
    @Environment(Store.self) private var store
    @State private var confirmation: ProposalAction?
    @State private var error: String?
    @State private var result: ProposalsResult?
    @State private var undoing = false
    @State private var busy = false

    private var draftOpen: Bool { run.agentDraft != nil && run.agentDraft?.state == nil }
    private var draftReplaced: Bool {
        draftOpen && store.timeline(message.conversationId).contains { $0.at > message.at && $0.run?.agentDraft != nil }
    }
    private var openCount: Int { run.proposals.filter(\.pending).count + (draftOpen ? 1 : 0) }
    private var undoCount: Int {
        let draft = run.agentDraft
        let undoDraft = store.isAdmin && draft?.state == "created" && draft?.undo?.available() == true
        return run.proposals.filter { $0.canUndo(admin: store.isAdmin) }.count + (undoDraft ? 1 : 0)
    }

    // Group RPCs affect every open card. Don't send a group containing a change we can't show,
    // one the person already forwarded, or an older version of a newer proposal.
    private var canBatch: Bool {
        guard !draftReplaced, !(draftOpen && !store.isAdmin) else { return false }
        return run.proposals.enumerated().allSatisfy { index, p in
            !p.pending || (p.kind != .unknown && !store.replaced(p, in: message) && !store.forwarded.contains("\(message.id):\(index)"))
        }
    }
    private var canUndoAll: Bool {
        guard undoCount > 1 else { return false }
        if let d = run.agentDraft, d.state == "created", d.undo != nil, !store.isAdmin || d.undo?.available() != true { return false }
        return run.proposals.allSatisfy { $0.state != "applied" || $0.undo == nil || $0.canUndo(admin: store.isAdmin) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let draft = run.agentDraft { DraftCard(message: message, draft: draft) }
            ForEach(run.orderedProposals, id: \.self) { i in
                let p = run.proposals[i]
                ProposalCard(messageId: message.id, index: i, proposal: p, run: run, replaced: p.pending && store.replaced(p, in: message))
                    .id(p.id ?? "\(message.id):\(i)")
            }
            if !run.isWorking {
                if openCount > 1 && canBatch {
                    Button("Aplicar todos (\(openCount))") { confirmation = .applyAll(draft: draftOpen) }.buttonStyle(.big)
                    Button("Descartar todos") { confirmation = .dismissAll(draft: draftOpen) }.buttonStyle(.quiet)
                }
                if canUndoAll {
                    Button("Desfazer tudo (\(undoCount))") { confirmation = .undoAll }.buttonStyle(.soft)
                }
            }
            if let result { report(result) }
            if let error { Text(error).font(.callout).foregroundStyle(Theme.danger) }
            if busy { ProgressView() }
        }
        .disabled(busy || store.decidingProposals.contains(message.id))
        .confirmationDialog("Confirmar", isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }), presenting: confirmation) { action in
            Button("Confirmar") { submit(action) }
            Button("Cancelar", role: .cancel) {}
        } message: { action in
            switch action {
            case .undoAll: Text("Desfazer todas as mudanças disponíveis desta resposta?")
            case .dismissAll: Text("Descartar todas as propostas abertas desta resposta?")
            default: Text("Aplicar todas as propostas abertas desta resposta? Cada mudança pode dar certo ou falhar separadamente.")
            }
        }
    }

    @ViewBuilder private func report(_ result: ProposalsResult) -> some View {
        let done = result.applied.count + (result.draft?.agentId != nil ? 1 : 0)
        VStack(alignment: .leading, spacing: 6) {
            if done > 0 {
                if undoing { Text("Mudanças desfeitas: \(done)") }
                else { Text("Propostas aplicadas: \(done)") }
            }
            if !result.forwarded.isEmpty { Text("Enviadas aos admins: \(result.forwarded.count)") }
            if let failure = result.draft?.error { Text(failure).foregroundStyle(Theme.danger) }
            ForEach(result.failed.indices, id: \.self) { i in
                let f = result.failed[i]
                let title = run.proposals.indices.contains(f.index) ? run.proposals[f.index].title(in: store) : String(localized: "Proposta")
                Text("\(title) · \(f.error)").foregroundStyle(Theme.danger)
            }
        }
        .font(.callout).accessibilityElement(children: .combine)
    }

    private func submit(_ action: ProposalAction) {
        guard !busy, !run.isWorking, action == .undoAll ? canUndoAll : canBatch else { return }
        busy = true
        error = nil
        result = nil
        undoing = action == .undoAll
        Task {
            defer { busy = false }
            do { result = try await store.changeProposal(message.id, action) }
            catch { self.error = error.localizedDescription }
        }
    }
}

private struct ProposalCard: View {
    let messageId: String
    let index: Int
    let proposal: Proposal
    var run: Run? = nil
    var replaced = false
    @Environment(Store.self) private var store
    @State private var busy = false
    @State private var error: String?
    @State private var editing = false
    @State private var instructions = ""
    @State private var confirming = false

    private var forward: Bool { proposal.forAdmin && !store.isAdmin }
    private var sent: Bool { store.forwarded.contains("\(messageId):\(index)") }
    private var unmet: [String] { proposal.unmet(in: run, team: store.team) }
    private var destructive: Bool { proposal.kind == .archive || proposal.action == "delete" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(proposal.title(in: store), systemImage: proposal.icon)
                .font(.headline).fixedSize(horizontal: false, vertical: true)
            if let reason = proposal.reason, !reason.isEmpty { Text(reason).font(.callout).foregroundStyle(Theme.text2) }
            ProposalDetails(proposal: proposal)
            if let failure = error ?? (proposal.pending ? proposal.error : nil) {
                Text(failure).font(.callout).foregroundStyle(Theme.danger).textSelection(.enabled)
            }
            if busy { ProgressView() }
            if proposal.kind == .unknown {
                FullAppDecision()
            } else if let state = proposal.state {
                settled(state)
            } else if replaced {
                Text("Trocada por uma proposta mais nova.").font(.caption).foregroundStyle(Theme.text3)
            } else if sent {
                Pill(text: String(localized: "Enviado aos admins"))
            } else if run?.isWorking != true {
                actions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .disabled(busy || store.decidingProposals.contains(messageId))
        .confirmationDialog(proposal.title(in: store), isPresented: $confirming, titleVisibility: .visible) {
            Button("Confirmar", role: .destructive) { submit(.apply(index)) }
            Button("Cancelar", role: .cancel) {}
        }
        .sheet(isPresented: $editing) { instructionEditor }
        .onChange(of: proposal.state) { if $1 != nil { editing = false; confirming = false } }
    }

    @ViewBuilder private var actions: some View {
        if !unmet.isEmpty {
            Label("Crie antes: \(unmet.joined(separator: ", "))", systemImage: "person.badge.plus")
                .font(.callout).foregroundStyle(Theme.text2)
        }
        if store.isAdmin && proposal.kind == .agent, case .string(let current)? = proposal.changes["instructions"] {
            Button("Editar instruções", systemImage: "pencil") {
                instructions = current
                editing = true
            }
            .font(.callout.weight(.semibold))
        }
        Button {
            if destructive && !forward { confirming = true }
            else { submit(.apply(index)) }
        } label: {
            if forward { Text("Pedir a um admin") }
            else if proposal.kind == .team { Text("Criar time") }
            else { Text("Aplicar") }
        }
        .buttonStyle(.big).disabled(!forward && !unmet.isEmpty)
        Button("Descartar") { submit(.dismiss(index)) }.buttonStyle(.quiet)
    }

    @ViewBuilder private func settled(_ state: String) -> some View {
        switch state {
        case "applied":
            Pill(text: proposal.auto ? String(localized: "Aplicado automaticamente") : String(localized: "Aplicado"), color: Theme.good)
            if proposal.canUndo(admin: store.isAdmin) {
                Button("Desfazer", systemImage: "arrow.uturn.backward") { submit(.undo(index)) }.buttonStyle(.bordered)
            }
        case "dismissed": Pill(text: String(localized: "Descartado"))
        case "undone": Pill(text: String(localized: "Desfeito"))
        default: FullAppDecision()
        }
    }

    private var instructionEditor: some View {
        NavigationStack {
            Form {
                Section("Instruções novas") {
                    TextEditor(text: $instructions).frame(minHeight: 200)
                }
                if let error { Text(error).foregroundStyle(Theme.danger) }
            }
            .navigationTitle("Editar instruções")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { editing = false }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aplicar") { submit(.apply(index, instructions: instructions)) }
                        .disabled(busy || !store.isAdmin || !proposal.pending || replaced || instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .interactiveDismissDisabled(busy)
        }
    }

    private func submit(_ action: ProposalAction) {
        guard !busy, !replaced, !sent, run?.isWorking != true else { return }
        if case .undo = action {
            guard proposal.canUndo(admin: store.isAdmin) else { return }
        } else if !proposal.pending { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await store.changeProposal(messageId, action)
                editing = false
            } catch { self.error = error.localizedDescription }
        }
    }
}
