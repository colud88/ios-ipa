import SwiftUI

struct AuthView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var mode: Mode = .login
    @State private var email = ""
    @State private var password = ""
    @State private var nickname = ""
    @FocusState private var focus: Field?

    enum Mode: String, CaseIterable, Identifiable {
        case login, register
        var id: String { rawValue }
        var title: String { self == .login ? "登录" : "注册" }
    }

    private enum Field { case email, password, nickname }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header

                Picker("模式", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                VStack(spacing: 12) {
                    TextField("邮箱", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .textFieldStyle(.roundedBorder)

                    SecureField("密码（至少 \(auth.passwordMinLength) 位）", text: $password)
                        .focused($focus, equals: .password)
                        .textFieldStyle(.roundedBorder)

                    if mode == .register, !password.isEmpty {
                        passwordHintRow
                    }

                    if mode == .register {
                        TextField("昵称（可选）", text: $nickname)
                            .focused($focus, equals: .nickname)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                if let error = auth.errorText {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    focus = nil
                    Task {
                        if mode == .login {
                            await auth.login(email: email, password: password)
                        } else {
                            await auth.register(email: email, password: password, nickname: nickname)
                        }
                    }
                } label: {
                    HStack {
                        if auth.loading { ProgressView().tint(.white) }
                        Text(mode.title).font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(auth.loading)

                Button("跳过，先逛逛") { auth.continueAsGuest() }
                    .font(.footnote)

                if !AppConfig.isBackendEnabled {
                    Text("当前未配置后端地址（\(AppConfig.host)），登录会失败；可以先跳过登录使用全部本地功能。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
        }
    }

    /// 密码强度提示：只给建议，不拦截
    private var passwordHintRow: some View {
        let (strength, missing) = PasswordStrength.evaluate(password)
        let (color, label): (Color, String) = {
            switch strength {
            case .strong: return (.green, "强")
            case .medium: return (.orange, "中")
            case .weak:   return (.red, "弱")
            }
        }()
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("密码强度")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(color)
                Spacer()
                Text("\(password.count) / 至少 \(auth.passwordMinLength)")
                    .font(.caption2)
                    .foregroundStyle(password.count >= auth.passwordMinLength ? Color.secondary : Color.red)
            }
            if !missing.isEmpty {
                Text("建议再加：\(missing.joined(separator: "、"))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(auth.passwordHint)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.accentColor)
            Text("行情提醒").font(.title2.weight(.bold))
            Text("登录后可同步自选与提醒；也可以跳过，先本地使用。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 32)
    }
}
