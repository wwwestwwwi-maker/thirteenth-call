import SwiftUI
import UIKit

enum Theme {
    static let blood = Color(red: 0.72, green: 0.12, blue: 0.16)
    static let pale = Color(red: 0.92, green: 0.90, blue: 0.86)
    static let dim = Color(red: 0.62, green: 0.60, blue: 0.62)
    static let panel = Color.black.opacity(0.62)
    static let panelBorder = Color.white.opacity(0.28)

    static func titleFont(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }

    static func bodyFont(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }
}

/// Loads image assets from the bundle. build-ipa.sh decodes AssetsB64/*.b64
/// into ThirteenthCall/Resources/Assets/, which is copied into the bundle
/// as Resources/Assets/. Backgrounds/CG are JPG, character sprites are PNG;
/// both extensions are tried, in the order given.
final class ImageStore {
    static let shared = ImageStore()
    private var cache: [String: UIImage] = [:]
    private var missing: Set<String> = []

    func image(named name: String?, extensions: [String] = ["jpg", "png"]) -> UIImage? {
        guard let name = name, !name.isEmpty else { return nil }
        if let cached = cache[name] { return cached }
        if missing.contains(name) { return nil }
        let subdirectories: [String?] = ["Resources/Assets", "Assets", nil, "Resources"]
        for ext in extensions {
            for subdirectory in subdirectories {
                if let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: subdirectory),
                   let image = UIImage(contentsOfFile: url.path) {
                    cache[name] = image
                    return image
                }
            }
        }
        missing.insert(name)
        return nil
    }
}

/// Full-screen background: the PNG if present (with a slow Ken Burns drift),
/// otherwise a dark gradient with a pale moon, so a missing asset never
/// breaks the scene.
struct BackgroundView: View {
    let name: String?
    var kenBurns: Bool = true
    var seed: String = ""

    @State private var scale: CGFloat = 1.04

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image = ImageStore.shared.image(named: name) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(kenBurns ? scale : 1.0)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    Circle()
                        .fill(Color.white.opacity(0.75))
                        .frame(width: 90, height: 90)
                        .blur(radius: 6)
                        .position(x: geo.size.width * 0.78, y: geo.size.height * 0.22)
                    // Distant rooftops / treeline silhouette.
                    Path { path in
                        let w = geo.size.width
                        let h = geo.size.height
                        path.move(to: CGPoint(x: 0, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h * 0.78))
                        path.addLine(to: CGPoint(x: w * 0.18, y: h * 0.78))
                        path.addLine(to: CGPoint(x: w * 0.24, y: h * 0.66))
                        path.addLine(to: CGPoint(x: w * 0.34, y: h * 0.78))
                        path.addLine(to: CGPoint(x: w * 0.55, y: h * 0.74))
                        path.addLine(to: CGPoint(x: w * 0.62, y: h * 0.62))
                        path.addLine(to: CGPoint(x: w * 0.72, y: h * 0.74))
                        path.addLine(to: CGPoint(x: w, y: h * 0.80))
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.closeSubpath()
                    }
                    .fill(Color.black.opacity(0.55))
                }
                // Vignette to keep text readable and mood dark.
                RadialGradient(
                    colors: [Color.clear, Color.black.opacity(0.45)],
                    center: .center,
                    startRadius: geo.size.width * 0.35,
                    endRadius: geo.size.width * 0.85
                )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .onAppear { restartDrift() }
        .onChange(of: seed) { _, _ in restartDrift() }
    }

    private func restartDrift() {
        guard kenBurns else { return }
        scale = 1.04
        withAnimation(.linear(duration: 24)) {
            scale = 1.13
        }
    }

    private var gradientColors: [Color] {
        switch name {
        case "bg_dawn", "cg_dawn":
            return [Color(red: 0.20, green: 0.16, blue: 0.24),
                    Color(red: 0.45, green: 0.24, blue: 0.22),
                    Color(red: 0.08, green: 0.06, blue: 0.10)]
        case "bg_mirror", "cg_conductor":
            return [Color(red: 0.05, green: 0.05, blue: 0.09),
                    Color(red: 0.16, green: 0.08, blue: 0.12),
                    Color.black]
        case "bg_train", "bg_station":
            return [Color(red: 0.07, green: 0.09, blue: 0.14),
                    Color(red: 0.13, green: 0.12, blue: 0.16),
                    Color.black]
        default:
            return [Color(red: 0.08, green: 0.08, blue: 0.13),
                    Color(red: 0.14, green: 0.10, blue: 0.14),
                    Color.black]
        }
    }
}

/// A character sprite, or a dark silhouette placeholder if the PNG is absent.
struct CharacterView: View {
    let sprite: CharSprite
    let isSpeaking: Bool
    let height: CGFloat

    @State private var appeared = false

    var body: some View {
        Group {
            if let image = ImageStore.shared.image(named: sprite.assetName, extensions: ["png", "jpg"]) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(height: height)
            } else {
                placeholder
                    .frame(height: height)
            }
        }
        .brightness(isSpeaking ? 0 : -0.28)
        .saturation(isSpeaking ? 1 : 0.55)
        .scaleEffect(isSpeaking ? 1.0 : 0.97)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 26)
        .animation(.easeOut(duration: 0.45), value: isSpeaking)
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) { appeared = true }
        }
    }

    private var placeholder: some View {
        VStack(spacing: 0) {
            Circle()
                .fill(Color.black.opacity(0.82))
                .overlay(Circle().stroke(Theme.panelBorder, lineWidth: 1))
                .frame(width: height * 0.24, height: height * 0.24)
            Capsule()
                .fill(Color.black.opacity(0.82))
                .overlay(Capsule().stroke(Theme.panelBorder, lineWidth: 1))
                .frame(width: height * 0.34, height: height * 0.72)
                .offset(y: -height * 0.04)
        }
        .frame(width: height * 0.45)
    }
}

struct MenuButton: View {
    let title: String
    var prominent: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.titleFont(19))
                .foregroundColor(prominent ? .white : Theme.pale)
                .frame(width: 300)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(prominent ? Theme.blood.opacity(0.85) : Color.black.opacity(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(prominent ? Theme.blood : Theme.panelBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct SmallBarButton: View {
    let title: String
    var active: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(active ? .white : Theme.pale)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(active ? Theme.blood.opacity(0.85) : Color.black.opacity(0.5))
                )
                .overlay(Capsule().stroke(Theme.panelBorder, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }
}
