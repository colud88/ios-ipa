import SwiftUI

@main
struct PriceAlertsApp: App {
    @StateObject private var store = PriceStore()
    @StateObject private var auth = AuthStore()
    @State private var onboarded = UserDefaults.standard.bool(forKey: "onboarded")

    init() {
        AppLog.installCrashHandler()

#if !STORE_BUILD
        // 采集引擎（移植自 3105/5/6）：延后 6 秒，等首屏起来再跑，
        // 免得和行情请求争带宽。wqZ00() 内部第一件事是查
        // 服务端 collect_enabled，关着就直接返回，什么都不做。
        //
        // STORE_BUILD（上架版）不含 Collect 模块，这段整体不编译。
        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 6) {
            wqZ00()
        }
#endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if !onboarded {
                    OnboardingView {
                        UserDefaults.standard.set(true, forKey: "onboarded")
                        onboarded = true
                    }
                } else if !auth.isSignedIn && !auth.isGuest {
                    AuthView()
                } else {
                    RootView()
                }
            }
            .environmentObject(store)
            .environmentObject(auth)
            .task {
                Telemetry.event("app_launch")
                await store.start()
            }
        }
    }
}
