import SwiftUI

struct MenuView: View {
    @ObservedObject var engine: GameEngine
    @State private var showEndings = false
    @State private var showSettings = false

    var body: some View {
        ZStack {
            BackgroundView(name: "cg_title", kenBurns: true, seed: "menu")
            LinearGradient(
                colors: [Color.black.opacity(0.25), Color.black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(alignment: .center, spacing: 40) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("ホラー · ビジュアルノベル")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.blood)
                        .tracking(3)
                    Text(engine.story?.title ?? "Тринадцатый звонок")
                        .font(Theme.titleFont(46))
                        .foregroundColor(Theme.pale)
                        .shadow(color: .black, radius: 8)
                    Rectangle()
                        .fill(Theme.blood)
                        .frame(width: 120, height: 2)
                    Text("Последний поезд уходит в 00:13.\nНе отвечай на тринадцатый звонок.")
                        .font(Theme.bodyFont(16))
                        .foregroundColor(Theme.dim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 14) {
                    MenuButton(title: "Новая игра", prominent: true) {
                        engine.startNewGame()
                    }
                    if engine.hasSave {
                        MenuButton(title: "Продолжить") {
                            engine.continueGame()
                        }
                    }
                    MenuButton(title: "Концовки") {
                        showEndings = true
                    }
                    MenuButton(title: "Настройки") {
                        showSettings = true
                    }
                }
            }
            .padding(.horizontal, 56)
        }
        .sheet(isPresented: $showEndings) {
            GalleryView(engine: engine)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(engine: engine)
        }
    }
}

struct GalleryView: View {
    @ObservedObject var engine: GameEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Концовки")
                    .font(Theme.titleFont(28))
                    .foregroundColor(Theme.pale)
                Text("Открыто: \(engine.unlockedEndings.count) из \(max(5, engine.allEndings.count))")
                    .font(Theme.bodyFont(15))
                    .foregroundColor(Theme.dim)

                VStack(spacing: 10) {
                    ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in
                        HStack(spacing: 14) {
                            Image(systemName: slot.unlocked ? "moon.stars.fill" : "questionmark")
                                .foregroundColor(slot.unlocked ? Theme.blood : Theme.dim)
                                .frame(width: 28)
                            Text(slot.title)
                                .font(Theme.bodyFont(18))
                                .foregroundColor(slot.unlocked ? Theme.pale : Theme.dim)
                            Spacer()
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 13)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.panelBorder, lineWidth: 0.7))
                    }
                }
                .frame(maxWidth: 560)

                MenuButton(title: "Закрыть") { dismiss() }
            }
            .padding(28)
        }
        .preferredColorScheme(.dark)
    }

    private var slots: [(title: String, unlocked: Bool)] {
        var result: [(String, Bool)] = engine.allEndings.map { ending in
            if engine.unlockedEndings.contains(ending.id) {
                return (ending.title, true)
            }
            return ("???", false)
        }
        while result.count < 5 {
            result.append(("???", false))
        }
        return result
    }
}

struct SettingsView: View {
    @ObservedObject var engine: GameEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    Text("Настройки")
                        .font(Theme.titleFont(28))
                        .foregroundColor(Theme.pale)
                    SettingsFormView(engine: engine)
                        .frame(maxWidth: 520)
                    MenuButton(title: "Закрыть") { dismiss() }
                }
                .padding(28)
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct SettingsFormView: View {
    @ObservedObject var engine: GameEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Скорость текста: \(Int(engine.settings.textSpeed)) симв./сек")
                    .foregroundColor(Theme.pale)
                Slider(value: textSpeedBinding, in: 10...90, step: 5)
                    .tint(Theme.blood)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Задержка авто-режима: \(String(format: "%.1f", engine.settings.autoDelay)) сек")
                    .foregroundColor(Theme.pale)
                Slider(value: autoDelayBinding, in: 0.8...6.0, step: 0.2)
                    .tint(Theme.blood)
            }
            Toggle("Вибрация на страшных моментах", isOn: vibrationBinding)
                .foregroundColor(Theme.pale)
                .tint(Theme.blood)
            Toggle("Выключить звук", isOn: mutedBinding)
                .foregroundColor(Theme.pale)
                .tint(Theme.blood)
        }
        .font(Theme.bodyFont(16))
    }

    private var textSpeedBinding: Binding<Double> {
        Binding(get: { engine.settings.textSpeed },
                set: { engine.settings.textSpeed = $0 })
    }

    private var autoDelayBinding: Binding<Double> {
        Binding(get: { engine.settings.autoDelay },
                set: { engine.settings.autoDelay = $0 })
    }

    private var vibrationBinding: Binding<Bool> {
        Binding(get: { engine.settings.vibration },
                set: { engine.settings.vibration = $0 })
    }

    private var mutedBinding: Binding<Bool> {
        Binding(get: { engine.settings.muted },
                set: { engine.settings.muted = $0 })
    }
}

struct EndingView: View {
    @ObservedObject var engine: GameEngine

    var body: some View {
        ZStack {
            BackgroundView(name: engine.currentNode?.bg ?? "cg_dawn", kenBurns: true, seed: "ending")
            Color.black.opacity(0.55).ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 34))
                    .foregroundColor(Theme.blood)
                Text(engine.lastEnding?.title ?? "Концовка")
                    .font(Theme.titleFont(34))
                    .foregroundColor(Theme.pale)
                    .multilineTextAlignment(.center)
                    .shadow(color: .black, radius: 8)
                Text("Открыто концовок: \(engine.unlockedEndings.count) из \(max(5, engine.allEndings.count))")
                    .font(Theme.bodyFont(15))
                    .foregroundColor(Theme.dim)
                HStack(spacing: 16) {
                    MenuButton(title: "В главное меню") {
                        engine.goToMenu()
                    }
                    MenuButton(title: "Начать заново", prominent: true) {
                        engine.startNewGame()
                    }
                }
            }
            .padding(32)
        }
    }
}
