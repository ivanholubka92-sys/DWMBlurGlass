import AppKit
import SwiftUI

enum WardrobeTab: String, CaseIterable, Identifiable {
    case hat = "Hat", face = "Face", body = "Body", clothes = "Clothes"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .hat: return "crown.fill"
        case .face: return "face.smiling"
        case .body: return "circle.circle"
        case .clothes: return "tshirt.fill"
        }
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct OptionCell: View {
    let title: String
    let image: NSImage
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 66)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.72))
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.16 : (hover ? 0.10 : 0.05)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? Color(red: 0.45, green: 0.80, blue: 1.0) : Color.white.opacity(0.08),
                                  lineWidth: selected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct WardrobeView: View {
    @ObservedObject var store: OutfitStore
    @State private var tab: WardrobeTab = .hat
    @State private var status: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
    private let cellSize = CGSize(width: 84, height: 96)

    var body: some View {
        ZStack {
            VisualEffectBackground().ignoresSafeArea()
            VStack(spacing: 12) {
                header
                tabBar
                ScrollView(.vertical, showsIndicators: false) {
                    content
                        .padding(.vertical, 2)
                }
                sendButton
            }
            .padding(.horizontal, 18)
            .padding(.top, 30)
            .padding(.bottom, 16)
        }
        .frame(width: 440, height: 620)
        .preferredColorScheme(.dark)
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: SnowmanRenderer.thumbnail(store.outfit, focus: .full, size: CGSize(width: 64, height: 80)))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 56, height: 70)
            VStack(alignment: .leading, spacing: 2) {
                Text("Looking sharp.")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                Text("Dress up your snow buddy")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                store.outfit = Outfit.random()
            } label: {
                Image(systemName: "dice.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.white.opacity(0.1)))
            }
            .buttonStyle(.plain)
            .help("Surprise me")
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(WardrobeTab.allCases) { t in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { tab = t }
                } label: {
                    Label(t.rawValue, systemImage: t.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tab == t ? Color.white : Color.white.opacity(0.65))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(tab == t ? Color.white.opacity(0.18) : Color.clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.black.opacity(0.28)))
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .hat:
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(HatStyle.grid, id: \.self) { h in
                    cell(h.title, selected: store.outfit.hat == h, focus: .full,
                         preview: { $0.hat = h },
                         apply: { $0.hat = ($0.hat == h) ? .off : h })
                }
            }
        case .face:
            VStack(alignment: .leading, spacing: 14) {
                section("Nose") {
                    ForEach(NoseStyle.allCases, id: \.self) { n in
                        cell(n.title, selected: store.outfit.nose == n, focus: .head, preview: { $0.nose = n })
                    }
                }
                section("Eyes") {
                    ForEach(EyeStyle.allCases, id: \.self) { e in
                        cell(e.title, selected: store.outfit.eyes == e, focus: .head, preview: { $0.eyes = e })
                    }
                }
                section("Glasses") {
                    ForEach(GlassesStyle.allCases, id: \.self) { g in
                        cell(g.title, selected: store.outfit.glasses == g, focus: .head, preview: { $0.glasses = g })
                    }
                }
                section("Mustache") {
                    ForEach(MustacheStyle.allCases, id: \.self) { m in
                        cell(m.title, selected: store.outfit.mustache == m, focus: .head, preview: { $0.mustache = m })
                    }
                }
            }
        case .body:
            VStack(alignment: .leading, spacing: 14) {
                section("Buttons") {
                    ForEach(CoatButtons.allCases, id: \.self) { b in
                        cell(b.title, selected: store.outfit.buttons == b, focus: .full, preview: { $0.buttons = b })
                    }
                }
                section("Size") {
                    ForEach(BodySize.allCases, id: \.self) { s in
                        cell(s.title, selected: store.outfit.size == s, focus: .full, preview: { $0.size = s })
                    }
                }
                section("Snow") {
                    ForEach(SnowColor.allCases, id: \.self) { c in
                        cell(c.title, selected: store.outfit.snow == c, focus: .full, preview: { $0.snow = c })
                    }
                }
            }
        case .clothes:
            VStack(alignment: .leading, spacing: 14) {
                section("Scarf") {
                    ForEach(ScarfStyle.allCases, id: \.self) { s in
                        cell(s.title, selected: store.outfit.scarf == s, focus: .full, preview: { $0.scarf = s })
                    }
                }
                section("Sweater") {
                    ForEach(SweaterStyle.allCases, id: \.self) { s in
                        cell(s.title, selected: store.outfit.sweater == s, focus: .full, preview: { $0.sweater = s })
                    }
                }
                section("Bow tie") {
                    ForEach(BowTieStyle.allCases, id: \.self) { b in
                        cell(b.title, selected: store.outfit.bowTie == b, focus: .full, preview: { $0.bowTie = b })
                    }
                }
            }
        }
    }

    private func section<C: View>(_ title: String, _ items: @ViewBuilder () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 10) { items() }
        }
    }

    private func cell(_ title: String, selected: Bool, focus: SnowmanRenderer.Focus,
                      preview: @escaping (inout Outfit) -> Void,
                      apply: ((inout Outfit) -> Void)? = nil) -> some View {
        var look = store.outfit
        preview(&look)
        let image = SnowmanRenderer.thumbnail(look, focus: focus, size: cellSize)
        return OptionCell(title: title, image: image, selected: selected) {
            var o = store.outfit
            if let apply { apply(&o) } else { preview(&o) }
            store.outfit = o
        }
    }

    private var sendButton: some View {
        VStack(spacing: 6) {
            Button(action: send) {
                HStack(spacing: 8) {
                    Image(systemName: "paperplane.fill")
                    Text("Send to a friend")
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.27, green: 0.83, blue: 0.43),
                                                      Color(red: 0.13, green: 0.65, blue: 0.31)],
                                             startPoint: .top, endPoint: .bottom))
                )
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            if let status {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func send() {
        do {
            let url = try SnapshotExporter.saveToDesktop(store.outfit)
            status = "Saved “\(url.lastPathComponent)” to your Desktop."
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            status = "Couldn’t save the picture: \(error.localizedDescription)"
        }
    }
}

/// Dark, vibrant, rounded window hosting the SwiftUI wardrobe.
@MainActor
final class WardrobeController: NSObject {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 620),
                             styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Looking sharp."
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isOpaque = false
            w.backgroundColor = .clear
            w.appearance = NSAppearance(named: .darkAqua)
            w.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            w.standardWindowButton(.miniaturizeButton)?.isHidden = true
            w.standardWindowButton(.zoomButton)?.isHidden = true
            w.contentView = NSHostingView(rootView: WardrobeView(store: OutfitStore.shared))
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
