import SwiftUI

/// Pick a pass and send a Mobile Money payment request (the administrator approves it on the PC).
struct PassView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss
    var focus = "watch"          // which kind of pass to show first: "watch" or "download"
    @State private var data: PlansResponse?
    @State private var phone = ""
    @State private var chosen = ""
    @State private var busy = false
    @State private var message: String?
    @State private var done: PayResponse?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let d = done {
                            doneView(d)
                        } else if let d = data {
                            plansView(d)
                        } else if let m = message {
                            Text(m).foregroundColor(Theme.muted)
                        } else {
                            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Get a pass")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .task {
            await loadPlans()
        }
    }

    private func money(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return "UGX " + (f.string(from: NSNumber(value: n)) ?? String(n))
    }

    @ViewBuilder
    private func plansView(_ d: PlansResponse) -> some View {
        Text("A watch pass lets you watch. Saving movies on your phone needs a separate download pass. Without a watch pass you can still see the first 30 seconds of any movie.")
            .font(.subheadline)
            .foregroundColor(Theme.muted)
        if d.waiting {
            Text("We already have your payment request. Your pass is added as soon as the payment is confirmed.")
                .font(.subheadline)
                .foregroundColor(Theme.gold)
        }
        ForEach(kindOrder(d), id: \.self) { kind in
            if hasKinds(d) {
                Text(kind == "download" ? "Download passes" : "Watch passes")
                    .font(.title3.bold())
                    .foregroundColor(.white)
                    .padding(.top, 6)
            }
            ForEach(d.plans.filter { $0.kind == kind }) { p in
                planButton(p)
            }
        }
        phoneAndSend(d)
    }

    private func hasKinds(_ d: PlansResponse) -> Bool {
        return Set(d.plans.map { $0.kind }).count > 1
    }

    private func kindOrder(_ d: PlansResponse) -> [String] {
        let kinds = Set(d.plans.map { $0.kind })
        let first = focus == "download" ? "download" : "watch"
        let second = first == "watch" ? "download" : "watch"
        return [first, second].filter { kinds.contains($0) }
    }

    @ViewBuilder
    private func planButton(_ p: Plan) -> some View {
            Button {
                chosen = p.id
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.headline).foregroundColor(.white)
                        Text(p.caption).font(.caption).foregroundColor(Theme.muted)
                    }
                    Spacer()
                    Text(money(p.price)).font(.headline).foregroundColor(.white)
                    Image(systemName: chosen == p.id ? "largecircle.fill.circle" : "circle")
                        .foregroundColor(Theme.accent)
                }
                .padding(14)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
    }

    @ViewBuilder
    private func phoneAndSend(_ d: PlansResponse) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your Mobile Money number (MTN or Airtel)")
                .font(.caption)
                .foregroundColor(Theme.muted)
            TextField("0772 123456", text: $phone)
                .keyboardType(.phonePad)
                .padding(12)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        if let m = message {
            Text(m)
                .font(.footnote)
                .foregroundColor(Color(red: 1.0, green: 0.41, blue: 0.51))
        }
        Button {
            pay()
        } label: {
            HStack {
                if busy { ProgressView().tint(.white) }
                Text("Send payment request")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(busy || chosen.isEmpty || d.waiting)
    }

    @ViewBuilder
    private func doneView(_ d: PayResponse) -> some View {
        Text("Request sent")
            .font(.title2.bold())
            .foregroundColor(.white)
        Text("Send " + money(d.amount) + " by Mobile Money to " + d.payTo + ". Use the reference below. Your pass is added as soon as the payment is confirmed.")
            .font(.subheadline)
            .foregroundColor(Color(white: 0.85))
        Text(d.reference)
            .font(.system(size: 28, weight: .heavy, design: .monospaced))
            .foregroundColor(Theme.gold)
        Button("Done") {
            Task {
                await library.load(session)
                dismiss()
            }
        }
        .buttonStyle(PrimaryButtonStyle())
    }

    private func loadPlans() async {
        do {
            let d: PlansResponse = try await session.get("/api/plans")
            data = d
            if phone.isEmpty { phone = d.phone }
            library.access = d.access
        } catch {
            message = error.localizedDescription
        }
    }

    private func pay() {
        message = nil
        busy = true
        let number = phone
        var planName = chosen
        var kind = "watch"
        if let p = data?.plans.first(where: { $0.id == chosen }) {
            planName = p.name
            kind = p.kind
        }
        let plan = planName
        Task {
            do {
                let r: PayResponse = try await session.post("/api/pay", ["plan": plan, "kind": kind, "phone": number])
                done = r
            } catch {
                message = error.localizedDescription
            }
            busy = false
        }
    }
}
