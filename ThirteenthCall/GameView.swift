import SwiftUI
import UIKit

struct GameView: View {
    @ObservedObject var engine: GameEngine

    @State private var shownCharacters = 0
    @State private var autoMode = false
    @State private var showBacklog = false
    @State private var showMenu = false
    @State private var effectOffset = CGSize.zero
    @State private var redOpacity = 0.0
    @State private var fadeOpacity = 0.0
    @State private var indicatorDown = false

    private let typeTimer = Timer.publish(every: 0.03, on: .main, in: .common).autoconnect()

    private var node: StoryNode? { engine.currentNode }
    private var fullText: String { node?.text ?? "" }
    private var typingDone: Bool { shownCharacters >= fullText.count }
    private var visibleText: String { String(fullText.prefix(shownCharacters)) }
    private var hasChoices: Bool { !(node?.choices?.isEmpty ?? true) }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                BackgroundView(name: node?.bg, kenBurns: true, seed: node?.id ?? "")
                    .offset(effectOffset)
                    .onTapGesture { handleTap() }

                charactersLayer(height: geo.size.height)
                    .offset(effectOffset)
                    .allowsHitTesting(false)

                if node?.effect == "rain" {
                    RainView()
                        .allowsHitTesting(false)
                }

                if redOpacity > 0 {
                    RadialGradient(
                        colors: [Color.clear, Theme.blood.opacity(redOpacity)],
                        center: .center,
                        startRadius: geo.size.width * 0.25,
                        endRadius: geo.size.width * 0.75
                    )
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }

                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    if hasChoices && typingDone {
                        choicesLayer
                        Spacer().frame(height: 18)
                    }
                    dialogueBox
                        .padding(.horizontal, 36)
                        .padding(.bottom, 20)
                }

                if fadeOpacity > 0 {
                    Color.black.opacity(fadeOpacity)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
        }
        .onAppear {
            resetTyping()
            runEffect()
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                indicatorDown = true
            }
        }
        .onChange(of: node?.id) { _, _ in
            resetTyping()
            runEffect()
        }
        .onReceive(typeTimer) { _ in
            guard !typingDone else { return }
            let step = max(1, Int(engine.settings.textSpeed * 0.03))
            shownCharacters = min(fullText.count, shownCharacters + step)
        }
        .task(id: autoTaskId) {
            guard autoMode, typingDone, !hasChoices else { return }
            let delay = UInt64(engine.settings.autoDelay * 1_000_000_000)
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, autoMode, typingDone, !hasChoices else { return }
            engine.advance()
        }
        .sheet(isPresented: $showBacklog) {
            BacklogView(engine: engine)
        }
        .sheet(isPresented: $showMenu) {
            GameMenuView(engine: engine)
        }
    }

    private var autoTaskId: String {
        "\(node?.id ?? "-")|\(autoMode)|\(typingDone)"
    }

    // MARK: - Layers

    private func charactersLayer(height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            ForEach(Array((node?.chars ?? []).enumerated()), id: \.offset) { _, sprite in
                CharacterView(
                    sprite: sprite,
                    isSpeaking: isSpeaking(sprite),
                    height: height * 0.94
                )
                .frame(maxWidth: .infinity, alignment: alignment(for: sprite.pos))
                .padding(.horizontal, 70)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func alignment(for pos: String?) -> Alignment {
        switch pos {
        case "left": return .bottomLeading
        case "right": return .bottomTrailing
        default: return .bottom
        }
    }

    private func isSpeaking(_ sprite: CharSprite) -> Bool {
        guard let speaker = node?.speaker, !speaker.isEmpty else { return true }
        let names: [String: String] = [
            "misaki": "Мисаки",
            "ren": "Рэн",
            "yuki": "Юки",
            "conductor": "Кондуктор"
        ]
        if let name = names[sprite.id] {
            return speaker == name
        }
        return speaker.lowercased() == sprite.id.lowercased()
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            if let chapter = node?.chapter, !chapter.isEmpty {
                Text(chapter)
                    .font(.system(size: 13, weight: .semibold, design: .serif))
                    .foregroundColor(Theme.pale)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
                    .overlay(Capsule().stroke(Theme.panelBorder, lineWidth: 0.7))
            }
            Spacer()
            SmallBarButton(title: "Авто", active: autoMode) {
                autoMode.toggle()
            }
            SmallBarButton(title: "Пропуск") {
                autoMode = false
                shownCharacters = fullText.count
                engine.skip()
            }
            SmallBarButton(title: "Журнал") {
                showBacklog = true
            }
            SmallBarButton(title: "Меню") {
                showMenu = true
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
    }

    private var choicesLayer: some View {
        ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 12) {
            ForEach(Array((node?.choices ?? []).enumerated()), id: \.offset) { _, choice in
                Button {
                    autoMode = false
                    engine.choose(choice)
                } label: {
                    Text(choice.text)
                        .font(Theme.bodyFont(18))
                        .foregroundColor(Theme.pale)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 560)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.black.opacity(0.72))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Theme.blood.opacity(0.8), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        }
        .frame(maxHeight: 230)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private var dialogueBox: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6)
                .fill(Theme.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Theme.panelBorder, lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                if let speaker = node?.speaker, !speaker.isEmpty {
                    Text(speaker)
                        .font(Theme.titleFont(17))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Theme.blood.opacity(0.88))
                        )
                        .offset(y: -16)
                        .padding(.bottom, -10)
                }
                Text(visibleText)
                    .font(Theme.bodyFont(19))
                    .foregroundColor(Theme.pale)
                    .lineSpacing(5)
                    .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 14)

            if typingDone && !hasChoices {
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.blood)
                    .offset(y: indicatorDown ? 4 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 18)
                    .padding(.bottom, 10)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { handleTap() }
    }

    // MARK: - Interaction

    private func handleTap() {
        if !typingDone {
            shownCharacters = fullText.count
            return
        }
        if hasChoices { return }
        engine.advance()
    }

    private func resetTyping() {
        shownCharacters = 0
        if fullText.isEmpty {
            shownCharacters = 0
        }
    }

    private func runEffect() {
        let effect = node?.effect ?? "none"
        engine.haptic(for: effect)
        effectOffset = .zero
        redOpacity = 0

        switch effect {
        case "fade":
            fadeOpacity = 1
            withAnimation(.easeOut(duration: 0.9)) { fadeOpacity = 0 }
        case "red":
            withAnimation(.easeIn(duration: 0.25)) { redOpacity = 0.75 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                withAnimation(.easeOut(duration: 0.8)) { redOpacity = 0.28 }
            }
        case "shake", "glitch":
            let strength: CGFloat = effect == "glitch" ? 14 : 8
            Task { @MainActor in
                for index in 0..<10 {
                    let sign: CGFloat = index % 2 == 0 ? 1 : -1
                    effectOffset = CGSize(
                        width: sign * strength * CGFloat(10 - index) / 10,
                        height: sign * strength * 0.35
                    )
                    try? await Task.sleep(nanoseconds: 45_000_000)
                }
                effectOffset = .zero
            }
            if effect == "glitch" {
                withAnimation(.easeIn(duration: 0.15)) { redOpacity = 0.4 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    withAnimation(.easeOut(duration: 0.6)) { redOpacity = 0 }
                }
            }
        default:
            fadeOpacity = 0
        }
    }
}

/// Animated rain overlay drawn with Canvas.
struct RainView: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                var path = Path()
                for index in 0..<110 {
                    let seedX = Double((index * 73) % 997) / 997.0
                    let speed = 520.0 + Double((index * 37) % 260)
                    let x = seedX * Double(size.width + 60) - 30
                    let travel = Double(size.height) + 60
                    var y = (Double((index * 149) % 613) + time * speed)
                        .truncatingRemainder(dividingBy: travel) - 30
                    if y < -30 { y += travel }
                    path.move(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x - 4, y: y + 17))
                }
                context.stroke(
                    path,
                    with: .color(Color.white.opacity(0.32)),
                    lineWidth: 1
                )
            }
        }
        .ignoresSafeArea()
    }
}

struct BacklogView: View {
    @ObservedObject var engine: GameEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Журнал")
                    .font(Theme.titleFont(26))
                    .foregroundColor(Theme.pale)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(engine.backlog) { entry in
                            VStack(alignment: .leading, spacing: 3) {
                                if let speaker = entry.speaker, !speaker.isEmpty {
                                    Text(speaker)
                                        .font(Theme.titleFont(14))
                                        .foregroundColor(Theme.blood)
                                }
                                Text(entry.text)
                                    .font(Theme.bodyFont(16))
                                    .foregroundColor(Theme.pale)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if engine.backlog.isEmpty {
                            Text("Пока пусто.")
                                .foregroundColor(Theme.dim)
                        }
                    }
                    .padding(.horizontal, 30)
                }
                MenuButton(title: "Закрыть") { dismiss() }
                    .padding(.bottom, 18)
            }
            .padding(.top, 24)
        }
        .preferredColorScheme(.dark)
    }
}

struct GameMenuView: View {
    @ObservedObject var engine: GameEngine
    @Environment(\.dismiss) private var dismiss
    @State private var savedNote = false

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Text("Меню")
                        .font(Theme.titleFont(26))
                        .foregroundColor(Theme.pale)

                    MenuButton(title: "Продолжить игру", prominent: true) {
                        dismiss()
                    }
                    MenuButton(title: savedNote ? "Сохранено ✓" : "Сохранить") {
                        engine.autosave()
                        savedNote = true
                    }
                    MenuButton(title: "Загрузить сохранение") {
                        engine.continueGame()
                        dismiss()
                    }
                    MenuButton(title: "В главное меню") {
                        engine.autosave()
                        engine.goToMenu()
                        dismiss()
                    }

                    Divider()
                        .background(Theme.panelBorder)
                        .frame(maxWidth: 520)

                    SettingsFormView(engine: engine)
                        .frame(maxWidth: 520)
                }
                .padding(26)
            }
        }
        .preferredColorScheme(.dark)
    }
}
