import Foundation

/// `AICompass --probe` prints what each provider sees, without opening any window.
/// This is the honest way to verify the integration against the live machine.
enum Probe {
    static func run() {
        let providers: [TaskProvider] = [
            ClaudeProvider(),
            CodexProvider(),
            WindowProvider.chatGPT(),
            WindowProvider.gemini(),
        ]

        for p in providers {
            let t0 = Date()
            let tasks = p.scan()
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            print("\n=== \(p.provider.displayName)  (\(tasks.count) tasks, \(ms)ms)")
            for t in tasks.prefix(8) {
                let flag = t.isWindowLevel ? "[window]" : (t.isAlive ? "[live]" : "[past]")
                print("  \(flag) \(t.status.rawValue.padding(toLength: 10, withPad: " ", startingAt: 0)) \(t.title.prefix(52))")
                if let pj = t.projectPath { print("        cwd: \(pj)") }
                if let d = t.statusDetail { print("        \(d.prefix(90))") }
                if let u = t.jumpURL { print("        → \(u.absoluteString)") }
            }
            if tasks.count > 8 { print("  … \(tasks.count - 8) more") }
        }
        exit(0)
    }
}
