import SwiftUI

@main
struct ThirteenthCallApp: App {
    @StateObject private var engine = GameEngine()

    var body: some Scene {
        WindowGroup {
            ContentView(engine: engine)
                .preferredColorScheme(.dark)
                .statusBar(hidden: true)
                .onAppear {
                    engine.audio.start(muted: engine.settings.muted)
                }
        }
    }
}

struct ContentView: View {
    @ObservedObject var engine: GameEngine

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch engine.screen {
            case .menu:
                MenuView(engine: engine)
            case .game:
                GameView(engine: engine)
            case .ending:
                EndingView(engine: engine)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: engine.screen)
    }
}
