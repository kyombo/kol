import SwiftUI
import UIKit

/// First screen: a desk lamp with a swinging pull-string, then the address of the PC
/// and the Vyrel Movie Store user name and password in a rounded card.
struct AuthView: View {
    @EnvironmentObject var session: Session
    @AppStorage("lampAccent") private var storedAccent: String = LampPalette.defaultStored
    @State private var address = ""
    @State private var username = ""
    @State private var password = ""
    @State private var fullName = ""
    @State private var phone = ""
    @State private var registering = false
    @State private var showPass = false
    @State private var busy = false
    @State private var message: String?
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case address, name, phone, user, pass
    }

    private let cardColor = Color(red: 20.0 / 255.0, green: 23.0 / 255.0, blue: 26.0 / 255.0)
    private let fieldColor = Color(red: 12.0 / 255.0, green: 15.0 / 255.0, blue: 18.0 / 255.0)

    var body: some View {
        let acc = LampPalette.color(from: storedAccent)
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                lampArea(acc)
                ScrollView {
                    card(acc)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 40)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .onAppear {
            if address.isEmpty { address = session.baseURL }
            if username.isEmpty { username = session.username }
        }
    }

    // ---------- the lamp ----------

    private func lampArea(_ acc: Color) -> some View {
        ZStack(alignment: .topLeading) {
            LampScene(accent: acc)

            // fade into the page where the lamp area ends
            VStack {
                Spacer()
                LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 36)
            }
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 2) {
                Text("VYREL MOVIE STORE")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color(white: 0.93))
                Text("Movie Library")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
            .padding(.leading, 20)
            .padding(.top, 10)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 6) {
                Spacer()
                Text("LIGHT COLOUR")
                    .font(.system(size: 9, weight: .bold))
                    .kerning(0.8)
                    .foregroundColor(Color(white: 0.5))
                    .padding(.leading, 6)
                HStack(spacing: 6) {
                    ForEach(0..<LampPalette.presets.count, id: \.self) { i in
                        swatch(LampPalette.presets[i], acc)
                    }
                    customSwatch(acc)
                }
            }
            .padding(.leading, 16)
            .padding(.bottom, 10)
        }
        .frame(height: 320)
        .clipped()
    }

    private func swatch(_ c: Color, _ acc: Color) -> some View {
        let picked = LampPalette.same(c, acc)
        return Button(action: { storedAccent = LampPalette.stored(c) }) {
            Circle()
                .fill(c)
                .frame(width: 22, height: 22)
                .padding(5)
                .overlay(Circle().stroke(Color.white, lineWidth: picked ? 2 : 0))
        }
        .buttonStyle(.plain)
    }

    /// The "+" dot: opens the colour picker of the iPhone for any other colour.
    private func customSwatch(_ acc: Color) -> some View {
        var isCustom = true
        for c in LampPalette.presets {
            if LampPalette.same(c, acc) { isCustom = false }
        }
        let binding = Binding<Color>(
            get: { acc },
            set: { storedAccent = LampPalette.stored($0) }
        )
        return ZStack {
            Circle()
                .fill(Color(white: 0.13))
                .frame(width: 22, height: 22)
                .overlay(Circle().stroke(isCustom ? acc : Color(white: 0.3), lineWidth: isCustom ? 2.5 : 1))
            Image(systemName: "plus")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(Color(white: 0.9))
            ColorPicker("", selection: binding, supportsOpacity: false)
                .labelsHidden()
                .opacity(0.02)
                .frame(width: 32, height: 32)
        }
        .padding(5)
    }

    // ---------- the card ----------

    private func card(_ acc: Color) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("VYREL MOVIE STORE")
                .font(.system(size: 11, weight: .bold))
                .kerning(0.8)
                .foregroundColor(acc)
            Text(registering ? "Create account" : "Welcome")
                .font(.custom("Georgia", size: 32))
                .foregroundColor(.white)
            Text(registering ? "It is free and takes a few seconds." : "Sign in to continue watching.")
                .font(.footnote)
                .foregroundColor(Theme.muted)

            Picker("", selection: $registering) {
                Text("Sign in").tag(false)
                Text("Create account").tag(true)
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 6) {
                field("PC ADDRESS", $address, placeholder: "192.168.1.20:8750", secure: false, id: .address, keyboard: .URL, acc: acc)
                Text("On the PC: open Vyrel Movie Store, press the iPhone button and type the address it shows.")
                    .font(.caption2)
                    .foregroundColor(Theme.muted)
            }

            if registering {
                field("YOUR NAME", $fullName, placeholder: "Your full name", secure: false, id: .name, keyboard: .default, acc: acc)
                field("MOBILE MONEY NUMBER (OPTIONAL)", $phone, placeholder: "0772 123456", secure: false, id: .phone, keyboard: .phonePad, acc: acc)
            }
            field("USERNAME", $username, placeholder: "Enter username", secure: false, id: .user, keyboard: .default, acc: acc)
            field("PASSWORD", $password, placeholder: "Enter password", secure: true, id: .pass, keyboard: .default, acc: acc)

            HStack {
                Spacer()
                Button(action: { showPass.toggle() }) {
                    Text(showPass ? "Hide password" : "Show password")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                }
            }

            if let m = message {
                Text(m)
                    .font(.footnote)
                    .foregroundColor(Color(red: 1.0, green: 0.41, blue: 0.51))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button(action: submit) {
                HStack(spacing: 8) {
                    if busy { ProgressView().tint(LampPalette.textOn(acc)) }
                    Text(registering ? "Create account" : "Sign in")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(acc)
                .foregroundColor(LampPalette.textOn(acc))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(busy)
            .padding(.top, 4)

            if !registering {
                Button(action: submitOffline) {
                    Label("Sign in offline (no PC / no data)", systemImage: "wifi.slash")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundColor(acc)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(acc.opacity(0.7), lineWidth: 1.2))
                }
                .disabled(busy)
                Text("Offline needs only your user name and password, not the PC address. You then watch the movies saved on this iPhone.")
                    .font(.caption2)
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(22)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(acc.opacity(0.65), lineWidth: 1.2))
    }

    private func field(_ title: String, _ text: Binding<String>, placeholder: String, secure: Bool,
                       id: Field, keyboard: UIKeyboardType, acc: Color) -> some View {
        let focused = (focus == id)
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(Color(white: 0.6))
            Group {
                if secure && !showPass {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                        .keyboardType(keyboard)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .focused($focus, equals: id)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(fieldColor)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(focused ? acc : Color(white: 0.2), lineWidth: focused ? 1.5 : 1))
        }
    }

    // ---------- sign in ----------

    private func submitOffline() {
        message = nil
        do {
            try session.signInOffline(user: username, password: password)
        } catch {
            message = error.localizedDescription
        }
    }

    private func submit() {
        message = nil
        busy = true
        let isNew = registering
        Task {
            do {
                if isNew {
                    try await session.register(address: address, name: fullName, username: username,
                                               password: password, phone: phone)
                } else {
                    try await session.login(address: address, username: username, password: password)
                }
            } catch {
                message = error.localizedDescription
            }
            busy = false
        }
    }
}
