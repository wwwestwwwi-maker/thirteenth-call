import Foundation
import SwiftUI
import UIKit

@MainActor
final class GameEngine: ObservableObject {
    enum Screen {
        case menu
        case game
        case ending
    }

    @Published var screen: Screen = .menu
    @Published var story: Story?
    @Published var currentNode: StoryNode?
    @Published var flags: [String: FlagValue] = [:]
    @Published var backlog: [BacklogEntry] = []
    @Published var unlockedEndings: Set<String> = []
    @Published var hasSave = false
    @Published var lastEnding: Ending?
    @Published var settings: GameSettings {
        didSet {
            saveSettings()
            audio.setMuted(settings.muted)
        }
    }

    let audio = AmbientAudio()
    private var nodesById: [String: StoryNode] = [:]
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let save = "thirteenthcall.save"
        static let endings = "thirteenthcall.endings"
        static let settings = "thirteenthcall.settings"
    }

    init() {
        if let data = defaults.data(forKey: Keys.settings),
           let decoded = try? JSONDecoder().decode(GameSettings.self, from: data) {
            settings = decoded
        } else {
            settings = GameSettings()
        }
        if let saved = defaults.stringArray(forKey: Keys.endings) {
            unlockedEndings = Set(saved)
        }
        hasSave = defaults.data(forKey: Keys.save) != nil
        loadStory()
    }

    // MARK: - Loading

    private func loadStory() {
        // build-ipa.sh copies Story/story.json to
        // ThirteenthCall/Resources/Story/story.json, which lands in the
        // bundle as Resources/Story/story.json.
        let candidates: [(String?, String?)] = [
            ("Resources/Story", "story"),
            ("Story", "story"),
            (nil, "story"),
            ("Resources", "story")
        ]
        for (subdirectory, name) in candidates {
            if let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: subdirectory),
               let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode(Story.self, from: data) {
                story = decoded
                nodesById = Dictionary(decoded.nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                return
            }
        }
        // Fallback so the app still opens if story.json is missing/broken.
        let fallback = Story(
            title: "Тринадцатый звонок",
            start: "missing",
            nodes: [
                StoryNode(
                    id: "missing",
                    chapter: nil,
                    bg: "cg_title",
                    chars: nil,
                    speaker: nil,
                    text: "Файл истории не найден. Положи story.json в папку Story и пересобери приложение.",
                    effect: "fade",
                    next: nil,
                    choices: nil,
                    nextIf: nil,
                    ending: Ending(id: "missing", title: "Нет истории")
                )
            ]
        )
        story = fallback
        nodesById = ["missing": fallback.nodes[0]]
    }

    var allEndings: [Ending] {
        var seen = Set<String>()
        var result: [Ending] = []
        for node in story?.nodes ?? [] {
            if let ending = node.ending, !seen.contains(ending.id) {
                seen.insert(ending.id)
                result.append(ending)
            }
        }
        return result
    }

    // MARK: - Flow

    func startNewGame() {
        flags = [:]
        backlog = []
        lastEnding = nil
        screen = .game
        go(to: story?.start ?? "missing", record: true)
    }

    func continueGame() {
        guard let data = defaults.data(forKey: Keys.save),
              let save = try? JSONDecoder().decode(SaveState.self, from: data),
              nodesById[save.nodeId] != nil else {
            startNewGame()
            return
        }
        flags = save.flags
        backlog = save.backlog
        lastEnding = nil
        screen = .game
        go(to: save.nodeId, record: false)
    }

    func goToMenu() {
        screen = .menu
    }

    /// Tap on the dialogue: move to the next node.
    func advance() {
        guard let node = currentNode else { return }
        if let choices = node.choices, !choices.isEmpty {
            return // waiting for a choice
        }
        if let ending = node.ending {
            finish(ending: ending)
            return
        }
        if let next = resolveNext(from: node) {
            go(to: next, record: true)
        }
    }

    func choose(_ choice: Choice) {
        apply(set: choice.set)
        backlog.append(BacklogEntry(speaker: "Выбор", text: choice.text))
        go(to: choice.next, record: true)
    }

    /// Fast-forward until a choice or an ending (max 500 nodes).
    func skip() {
        var steps = 0
        while steps < 500, let node = currentNode {
            if let choices = node.choices, !choices.isEmpty { break }
            if node.ending != nil { break }
            guard let next = resolveNext(from: node) else { break }
            go(to: next, record: true)
            steps += 1
        }
    }

    private func resolveNext(from node: StoryNode) -> String? {
        if let conditions = node.nextIf {
            for condition in conditions {
                let flag = flags[condition.flag]
                if let equals = condition.equals, (flag?.boolValue ?? false) == equals {
                    return condition.next
                }
                if let gte = condition.gte, (flag?.intValue ?? 0) >= gte {
                    return condition.next
                }
            }
        }
        return node.next
    }

    private func go(to id: String, record: Bool) {
        guard let node = nodesById[id] else { return }
        currentNode = node
        if record, let text = node.text, !text.isEmpty {
            let alreadyLogged = backlog.last?.text == text && backlog.last?.speaker == node.speaker
            if !alreadyLogged {
                backlog.append(BacklogEntry(speaker: node.speaker, text: text))
                if backlog.count > 300 {
                    backlog.removeFirst(backlog.count - 300)
                }
            }
        }
        autosave()
    }

    private func apply(set: [String: FlagValue]?) {
        guard let set = set else { return }
        for (key, value) in set {
            switch value {
            case .bool:
                flags[key] = value
            case .int(let amount):
                let current = flags[key]?.intValue ?? 0
                flags[key] = .int(current + amount)
            }
        }
    }

    private func finish(ending: Ending) {
        lastEnding = ending
        unlockedEndings.insert(ending.id)
        defaults.set(Array(unlockedEndings), forKey: Keys.endings)
        screen = .ending
    }

    // MARK: - Persistence

    func autosave() {
        guard let node = currentNode else { return }
        let save = SaveState(nodeId: node.id, flags: flags, backlog: backlog)
        if let data = try? JSONEncoder().encode(save) {
            defaults.set(data, forKey: Keys.save)
            hasSave = true
        }
    }

    func deleteSave() {
        defaults.removeObject(forKey: Keys.save)
        hasSave = false
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Keys.settings)
        }
    }

    // MARK: - Haptics

    func haptic(for effect: String?) {
        guard settings.vibration else { return }
        switch effect {
        case "glitch", "shake":
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case "red":
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        default:
            break
        }
    }
}
