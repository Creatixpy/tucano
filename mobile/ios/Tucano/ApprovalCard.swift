import SwiftUI
import TucanoCore

/// For newer cards and secret-entry forms the phone doesn't know yet, open the signed-in server UI.
struct FullAppDecision: View {
    @Environment(Store.self) private var store

    var body: some View {
        Button("Abrir no Tucano completo", systemImage: "macwindow") { store.page = store.server.origin }
            .buttonStyle(.bordered)
    }
}

/// A grant and an account sign-in are different from approving one tool call. Use this same
/// presentation in chat, Today, the approvals list, and on delegated work.
struct ApprovalCard: View {
    let approval: Approval
    @Environment(Store.self) private var store
    @State private var token = ""
    @State private var signIn: ConnectorSignIn?
    @State private var error: String?
    @State private var started = false
    @State private var busy = false

    private var agent: Agent? { store.agent(approval.agentId) }
    private var name: String { agent?.name ?? String(localized: "Um agente") }
    private var connector: Connector? { store.connectors.first { $0.id == approval.connectorId } }
    private var title: String {
        if approval.isConnection { return String(localized: "Conectar minha conta no \(approval.connectorName)") }
        if approval.isAccess { return String(localized: "\(name) quer usar o \(approval.connectorName)") }
        return "\(approval.toolWords) · \(approval.connectorName)"
    }

    var body: some View {
        if approval.isOpen() && store.canDecide(approval) && !approval.isAccess && !approval.isConnection && !approval.needsFullApp {
            CallApprovalCard(approval: approval)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    AgentFace(agent: agent, size: 36)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.headline).fixedSize(horizontal: false, vertical: true)
                        if let by = approval.requestedBy, store.isShared {
                            Text("a pedido de \(store.name(ofPerson: by))").font(.caption).foregroundStyle(Theme.text2)
                        }
                        if let behalf = approval.behalf { Text(behalf).font(.caption).foregroundStyle(Theme.text2) }
                    }
                }
                if !approval.why.isEmpty { Text(approval.why).font(.callout).foregroundStyle(Theme.text2) }
                if !approval.isOpen() {
                    outcome
                } else if !store.canDecide(approval) {
                    Label("Aguardando quem pode decidir", systemImage: "clock").font(.callout).foregroundStyle(Theme.text2)
                } else if approval.needsFullApp {
                    FullAppDecision()
                } else {
                    actions.disabled(busy || store.decidingApprovals.contains(approval.id))
                }
                if busy { ProgressView() }
                if let error { Text(error).font(.caption).foregroundStyle(Theme.danger) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .sheet(item: $signIn) { ConnectorSignInSheet(signIn: $0).environment(store) }
            .onChange(of: approval.state) { if $1 != "pending" { signIn = nil; token = "" } }
        }
    }

    @ViewBuilder private var outcome: some View {
        switch approval.state {
        case "approved":
            Pill(text: approval.isConnection ? String(localized: "Conta conectada") : String(localized: "aprovada"), color: Theme.good)
        case "refused": Pill(text: String(localized: "recusada"), color: Theme.danger)
        case "pending", "expired": Pill(text: String(localized: "venceu"))
        default: Pill(text: approval.state)
        }
        if approval.result == "not_run" { Text("Não executado").font(.caption).foregroundStyle(Theme.text2) }
        if approval.result == "error" { Text("Falhou").font(.caption).foregroundStyle(Theme.danger) }
        if let details = approval.outcome ?? approval.reason { Text(details).font(.caption).foregroundStyle(Theme.text2) }
        if let person = approval.decidedBy, store.isShared {
            Text(store.name(ofPerson: person)).font(.caption).foregroundStyle(Theme.text3)
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 8) {
            if approval.isConnection {
                connection
            } else if approval.asksForWrite {
                if approval.noReadOnly {
                    Label("O \(approval.connectorName) não tem modo só leitura. Com acesso, \(name) também pode alterar dados lá.", systemImage: "exclamationmark.shield")
                        .font(.callout).foregroundStyle(Theme.danger)
                } else {
                    Text("Pra consultar e mudar coisas no \(approval.connectorName).").font(.callout)
                }
                Button("Perguntar a cada uso") { decide(true, askEach: true) }.buttonStyle(.big)
                Button("Liberar sempre") { decide(true) }.buttonStyle(.soft)
            } else {
                Text("Só pra consultar, sem mudar nada.").font(.callout)
                Button("Liberar a consulta") { decide(true) }.buttonStyle(.big)
            }
            Button("Agora não") { decide(false) }.buttonStyle(.quiet)
        }
    }

    @ViewBuilder private var connection: some View {
        if let connector {
            let byToken = connector.kind == "remote" && connector.auth == "token"
            if byToken {
                SecureField("Cole seu token", text: $token)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
            }
            Button("Conectar minha conta") { connect(byToken: byToken) }
                .buttonStyle(.big).disabled(byToken && token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if started { Text("Aguardando a conexão da sua conta.").font(.caption).foregroundStyle(Theme.text3) }
        } else {
            FullAppDecision()
        }
    }

    private func decide(_ approve: Bool, askEach: Bool = false) {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do { try await store.decide(approval, approve: approve, askEach: askEach) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func connect(byToken: Bool) {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false; token = "" }
            do {
                let secret = byToken ? token.trimmingCharacters(in: .whitespacesAndNewlines) : nil
                if let url = try await store.connectAccount(approval, token: secret) {
                    signIn = ConnectorSignIn(id: approval.connectorId, url: url)
                }
                started = true
            } catch { self.error = error.localizedDescription }
        }
    }
}
