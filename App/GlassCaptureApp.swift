import SwiftUI
import UIKit

@main
struct GlassCaptureApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// Scene string from the launch argument `-scene kind:background:variant`.
struct SceneSpec {
    let raw: String
    let kind: String
    let bg: String
    let variant: String

    init(_ s: String) {
        raw = s
        let p = s.split(separator: ":").map(String.init)
        kind = p.first ?? "shapes"
        bg = p.count > 1 ? p[1] : "checker"
        variant = p.count > 2 ? p[2] : "regular"
    }
}

enum GlassVariant {
    static func make(_ name: String) -> Glass {
        switch name {
        case "clear": return .clear
        case "tinted": return .regular.tint(.blue)
        case "tintedclear": return .clear.tint(.blue)
        case "interactive": return .regular.interactive()
        case "clearinteractive": return .clear.interactive()
        default: return .regular
        }
    }

    static let descriptions: [String: String] = [
        "regular": "Glass.regular",
        "clear": "Glass.clear",
        "tinted": "Glass.regular.tint(.blue)",
        "tintedclear": "Glass.clear.tint(.blue)",
        "interactive": "Glass.regular.interactive()",
        "clearinteractive": "Glass.clear.interactive()",
    ]
}

// MARK: - Frame recording

struct FramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct FrameInfo {
    var shape: String
    var extra: [String: Any] = [:]
}

final class FrameNotes {
    nonisolated(unsafe) static var notes: [String: [String: Any]] = [:]
}

extension View {
    /// Records this view's frame (global coordinates, points) under `name`.
    func recordFrame(_ name: String, _ note: [String: Any] = [:]) -> some View {
        FrameNotes.notes[name] = note
        return background(
            GeometryReader { g in
                Color.clear.preference(key: FramesKey.self, value: [name: g.frame(in: .global)])
            }
        )
    }
}

enum FrameWriter {
    static func write(spec: SceneSpec, frames: [String: CGRect], scheme: ColorScheme) {
        let screen = UIScreen.main
        var items: [[String: Any]] = []
        for (name, r) in frames.sorted(by: { $0.key < $1.key }) {
            var item: [String: Any] = [
                "name": name,
                "x": r.origin.x, "y": r.origin.y, "width": r.size.width, "height": r.size.height,
                "centerX": r.midX, "centerY": r.midY,
            ]
            for (k, v) in FrameNotes.notes[name] ?? [:] { item[k] = v }
            items.append(item)
        }
        let env = ProcessInfo.processInfo.environment
        let doc: [String: Any] = [
            "scene": spec.raw,
            "kind": spec.kind,
            "background": spec.bg,
            "backgroundDefinition": Backgrounds.definition(spec.bg),
            "variant": spec.variant,
            "variantAPI": GlassVariant.descriptions[spec.variant] ?? "",
            "colorScheme": scheme == .dark ? "dark" : "light",
            "units": "points; origin top-left of screen; multiply by screenScale for pixels",
            "screenWidth": screen.bounds.width,
            "screenHeight": screen.bounds.height,
            "screenScale": screen.scale,
            "systemVersion": UIDevice.current.systemVersion,
            "deviceModel": env["SIMULATOR_MODEL_IDENTIFIER"] ?? UIDevice.current.model,
            "deviceName": env["SIMULATOR_DEVICE_NAME"] ?? UIDevice.current.name,
            "reduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
            "increaseContrast": UIAccessibility.isDarkerSystemColorsEnabled,
            "reduceMotion": UIAccessibility.isReduceMotionEnabled,
            "frames": items,
        ]
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let data = try? JSONSerialization.data(withJSONObject: doc, options: [.prettyPrinted, .sortedKeys])
        else { return }
        try? data.write(to: dir.appendingPathComponent("frames.json"), options: .atomic)
    }
}

// MARK: - Root

struct RootView: View {
    let spec = SceneSpec(UserDefaults.standard.string(forKey: "scene") ?? "shapes:checker:regular")
    @Environment(\.colorScheme) private var scheme
    @State private var frames: [String: CGRect] = [:]

    var body: some View {
        content
            .onPreferenceChange(FramesKey.self) { value in
                frames = value
                FrameWriter.write(spec: spec, frames: value, scheme: scheme)
            }
            .onChange(of: scheme) { _, newScheme in
                FrameWriter.write(spec: spec, frames: frames, scheme: newScheme)
            }
    }

    @ViewBuilder var content: some View {
        switch spec.kind {
        case "plain": Canvas0(bg: spec.bg) { EmptyView() }
        case "shapes": Canvas0(bg: spec.bg) { ShapesScene(glass: GlassVariant.make(spec.variant)) }
        case "sizes": Canvas0(bg: spec.bg) { SizesScene(glass: GlassVariant.make(spec.variant)) }
        case "container": Canvas0(bg: spec.bg) { ContainerScene(glass: GlassVariant.make(spec.variant)) }
        case "controls": Canvas0(bg: spec.bg) { ControlsScene() }
        case "press": Canvas0(bg: spec.bg) { PressScene() }
        case "merge": Canvas0(bg: spec.bg) { MergeScene() }
        case "panel": Canvas0(bg: spec.bg) { PanelScene(glass: GlassVariant.make(spec.variant)) }
        case "toolbar": ToolbarScene(bg: spec.bg)
        case "tabbar": TabBarScene(bg: spec.bg)
        default: Canvas0(bg: spec.bg) { Text("unknown scene \(spec.raw)") }
        }
    }
}

/// Full-screen canvas: background plus absolutely positioned content, status bar
/// and home indicator hidden.
struct Canvas0<Content: View>: View {
    let bg: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        ZStack(alignment: .topLeading) {
            BackgroundView(name: bg)
            content()
        }
        .frame(width: UIScreen.main.bounds.width, height: UIScreen.main.bounds.height, alignment: .topLeading)
        .ignoresSafeArea()
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }
}

let screenW = UIScreen.main.bounds.width
let screenH = UIScreen.main.bounds.height
let cx = UIScreen.main.bounds.width / 2

// MARK: - Shapes

struct ShapesScene: View {
    let glass: Glass
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 120, height: 120)
                .glassEffect(glass, in: .circle)
                .recordFrame("circle120", ["shape": "circle", "diameter": 120])
                .position(x: cx, y: 170)

            Color.clear.frame(width: 44, height: 44)
                .glassEffect(glass, in: .circle)
                .recordFrame("circle44", ["shape": "circle", "diameter": 44])
                .position(x: cx, y: 290)

            Color.clear.frame(width: 220, height: 46)
                .glassEffect(glass, in: .capsule)
                .recordFrame("capsule220x46", ["shape": "capsule"])
                .position(x: cx, y: 375)

            Color.clear.frame(width: 300, height: 150)
                .glassEffect(glass, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .recordFrame("roundedRect300x150r32", ["shape": "RoundedRectangle(cornerRadius: 32, style: .continuous)", "cornerRadius": 32])
                .position(x: cx, y: 505)

            HStack(spacing: 0) {
                ForEach(["square.and.arrow.up", "heart", "ellipsis"], id: \.self) { name in
                    Image(systemName: name)
                        .font(.system(size: 19, weight: .medium))
                        .frame(width: 44, height: 44)
                        .recordFrame("groupIcon-\(name)", ["shape": "icon", "symbol": name, "pointSize": 19])
                }
            }
            .padding(.horizontal, 4)
            .glassEffect(glass, in: .capsule)
            .recordFrame("groupCapsuleIcons", ["shape": "capsule", "note": "HStack of 3 SF Symbols 19pt medium, 44x44 cells, 4pt horizontal padding"])
            .position(x: cx, y: 650)

            Text("Glass label")
                .font(.body)
                .frame(width: 160, height: 46)
                .glassEffect(glass, in: .capsule)
                .recordFrame("labelCapsule160x46", ["shape": "capsule", "text": "Glass label", "font": "body"])
                .position(x: cx, y: 745)
        }
        .frame(width: screenW, height: screenH, alignment: .topLeading)
    }
}

// MARK: - Sizes

struct SizesScene: View {
    let glass: Glass
    var body: some View {
        ZStack(alignment: .topLeading) {
            circle(24, 45, 100)
            circle(32, 105, 100)
            circle(44, 175, 100)
            circle(64, 265, 100)
            circle(88, 100, 230)
            circle(120, 275, 230)
            circle(160, cx, 400)
            capsule(28, 540)
            capsule(36, 595)
            capsule(46, 655)
            capsule(56, 725)
            capsule(72, 810)
        }
        .frame(width: screenW, height: screenH, alignment: .topLeading)
    }

    func circle(_ d: CGFloat, _ x: CGFloat, _ y: CGFloat) -> some View {
        Color.clear.frame(width: d, height: d)
            .glassEffect(glass, in: .circle)
            .recordFrame("circle\(Int(d))", ["shape": "circle", "diameter": d])
            .position(x: x, y: y)
    }

    func capsule(_ h: CGFloat, _ y: CGFloat) -> some View {
        Color.clear.frame(width: 260, height: h)
            .glassEffect(glass, in: .capsule)
            .recordFrame("capsule260x\(Int(h))", ["shape": "capsule", "height": h])
            .position(x: cx, y: y)
    }
}

// MARK: - Panels (large shapes, all centred on x = screen centre)

struct PanelScene: View {
    let glass: Glass
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 360, height: 300)
                .glassEffect(glass, in: RoundedRectangle(cornerRadius: 44, style: .continuous))
                .recordFrame("panel360x300r44", ["shape": "RoundedRectangle(cornerRadius: 44, style: .continuous)", "cornerRadius": 44])
                .position(x: cx, y: 230)
            Color.clear.frame(width: 240, height: 240)
                .glassEffect(glass, in: .circle)
                .recordFrame("circle240", ["shape": "circle", "diameter": 240])
                .position(x: cx, y: 545)
            Color.clear.frame(width: 200, height: 80)
                .glassEffect(glass, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .recordFrame("rect200x80r16", ["shape": "RoundedRectangle(cornerRadius: 16, style: .continuous)", "cornerRadius": 16])
                .position(x: cx, y: 760)
        }
        .frame(width: screenW, height: screenH, alignment: .topLeading)
    }
}

// MARK: - Container (merging at rest)

struct ContainerScene: View {
    let glass: Glass
    @Namespace private var ns
    let gaps: [CGFloat] = [0, 8, 16, 24, 32, 48]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(gaps.enumerated()), id: \.offset) { idx, gap in
                GlassEffectContainer(spacing: 40) {
                    HStack(spacing: gap) {
                        Color.clear.frame(width: 64, height: 64)
                            .glassEffect(glass, in: .circle)
                            .recordFrame("pair\(Int(gap))-left", ["shape": "circle", "diameter": 64, "gap": gap, "containerSpacing": 40])
                        Color.clear.frame(width: 64, height: 64)
                            .glassEffect(glass, in: .circle)
                            .recordFrame("pair\(Int(gap))-right", ["shape": "circle", "diameter": 64, "gap": gap, "containerSpacing": 40])
                    }
                }
                .position(x: cx, y: 90 + CGFloat(idx) * 100)
            }

            GlassEffectContainer(spacing: 20) {
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: ["sun.max", "moon", "star"][i])
                            .font(.system(size: 19, weight: .medium))
                            .frame(width: 48, height: 48)
                            .glassEffect(glass, in: .circle)
                            .glassEffectUnion(id: "u", namespace: ns)
                            .recordFrame("union-\(i)", ["shape": "circle", "diameter": 48, "spacing": 12, "union": true])
                    }
                }
            }
            .position(x: cx, y: 720)
        }
        .frame(width: screenW, height: screenH, alignment: .topLeading)
    }
}

// MARK: - Controls

struct ControlsScene: View {
    @State private var seg = 0
    @State private var value = 0.3
    @State private var on1 = false
    @State private var on2 = true

    var body: some View {
        VStack(spacing: 22) {
            HStack(spacing: 16) {
                Button("Glass") {}.buttonStyle(.glass)
                    .accessibilityIdentifier("btnGlass").recordFrame("buttonGlass")
                Button("Prominent") {}.buttonStyle(.glassProminent)
                    .accessibilityIdentifier("btnProminent").recordFrame("buttonGlassProminent")
            }
            HStack(spacing: 16) {
                Button("Large") {}.buttonStyle(.glass).controlSize(.large)
                    .recordFrame("buttonGlassLarge")
                Button("Large") {}.buttonStyle(.glassProminent).controlSize(.large)
                    .recordFrame("buttonGlassProminentLarge")
            }
            HStack(spacing: 16) {
                Button { } label: { Image(systemName: "plus") }
                    .buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large)
                    .recordFrame("buttonGlassCircle")
                Button { } label: { Image(systemName: "checkmark") }
                    .buttonStyle(.glassProminent).buttonBorderShape(.circle).controlSize(.large)
                    .recordFrame("buttonGlassProminentCircle")
                Button { } label: { Image(systemName: "xmark") }
                    .buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.extraLarge)
                    .recordFrame("buttonGlassCircleXL")
            }
            Picker("Segments", selection: $seg) {
                Text("One").tag(0)
                Text("Two").tag(1)
                Text("Three").tag(2)
            }
            .pickerStyle(.segmented)
            .frame(width: 320)
            .accessibilityIdentifier("segments")
            .recordFrame("segmented")

            Slider(value: $value)
                .frame(width: 320)
                .accessibilityIdentifier("slider")
                .recordFrame("slider")

            Toggle("Toggle off", isOn: $on1)
                .frame(width: 320)
                .accessibilityIdentifier("toggle1")
                .recordFrame("toggleOff")
            Toggle("Toggle on", isOn: $on2)
                .frame(width: 320)
                .accessibilityIdentifier("toggle2")
                .recordFrame("toggleOn")

            Menu("Menu") {
                Button("First", systemImage: "doc") {}
                Button("Second", systemImage: "folder") {}
                Divider()
                Button("Delete", systemImage: "trash", role: .destructive) {}
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("menu")
            .recordFrame("menuButton")
        }
        .padding(.top, 120)
        .frame(width: screenW, alignment: .top)
    }
}

// MARK: - Press (interactive glass)

struct PressScene: View {
    @State private var taps = 0
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 120, height: 120)
                .contentShape(Circle())
                .onTapGesture { taps += 1 }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityElement()
                .accessibilityIdentifier("pressCircle")
                .accessibilityAddTraits(.isButton)
                .recordFrame("pressCircle120", ["shape": "circle", "variant": "Glass.regular.interactive()"])
                .position(x: cx, y: 200)

            Text("Interactive")
                .frame(width: 220, height: 46)
                .contentShape(Capsule())
                .onTapGesture { taps += 1 }
                .glassEffect(.regular.interactive(), in: .capsule)
                .accessibilityIdentifier("pressCapsule")
                .recordFrame("pressCapsule220x46", ["shape": "capsule", "variant": "Glass.regular.interactive()"])
                .position(x: cx, y: 360)

            Color.clear.frame(width: 120, height: 120)
                .contentShape(Circle())
                .onTapGesture { taps += 1 }
                .glassEffect(.clear.interactive(), in: .circle)
                .accessibilityElement()
                .accessibilityIdentifier("pressClearCircle")
                .accessibilityAddTraits(.isButton)
                .recordFrame("pressClearCircle120", ["shape": "circle", "variant": "Glass.clear.interactive()"])
                .position(x: cx, y: 500)

            Button("Glass button") { taps += 1 }
                .buttonStyle(.glass)
                .controlSize(.large)
                .accessibilityIdentifier("pressButton")
                .recordFrame("pressButtonGlass")
                .position(x: cx, y: 640)

            Button("Prominent") { taps += 1 }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .accessibilityIdentifier("pressProminent")
                .recordFrame("pressButtonProminent")
                .position(x: cx, y: 730)
        }
        .frame(width: screenW, height: screenH, alignment: .topLeading)
    }
}

// MARK: - Merge (animated)

/// Two 80pt circles in a GlassEffectContainer(spacing: 40). Every 2 s the HStack
/// spacing animates between 120 and 0 with `withAnimation(.default)`, then the
/// pair morphs into one capsule via glassEffectID.
struct MergeScene: View {
    @Namespace private var ns
    @State private var gap: CGFloat = 120
    @State private var phase = 0
    @State private var single = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            GlassEffectContainer(spacing: 40) {
                HStack(spacing: gap) {
                    Color.clear.frame(width: 80, height: 80)
                        .glassEffect(.regular, in: .circle)
                        .recordFrame("mergeLeft")
                    Color.clear.frame(width: 80, height: 80)
                        .glassEffect(.regular, in: .circle)
                        .recordFrame("mergeRight")
                }
            }
            .position(x: cx, y: 250)

            GlassEffectContainer(spacing: 20) {
                HStack(spacing: 8) {
                    Image(systemName: "pencil")
                        .font(.system(size: 22, weight: .medium))
                        .frame(width: 60, height: 60)
                        .glassEffect(.regular, in: .circle)
                        .glassEffectID("a", in: ns)
                    if !single {
                        Image(systemName: "eraser")
                            .font(.system(size: 22, weight: .medium))
                            .frame(width: 60, height: 60)
                            .glassEffect(.regular, in: .circle)
                            .glassEffectID("b", in: ns)
                        Image(systemName: "lasso")
                            .font(.system(size: 22, weight: .medium))
                            .frame(width: 60, height: 60)
                            .glassEffect(.regular, in: .circle)
                            .glassEffectID("c", in: ns)
                    }
                }
            }
            .position(x: cx, y: 520)
        }
        .frame(width: screenW, height: screenH, alignment: .topLeading)
        .task {
            // Timeline: t=2s close gap, t=4s open gap, t=6s collapse toolbar, t=8s expand, repeat.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                phase += 1
                withAnimation(.default) {
                    switch phase % 4 {
                    case 1: gap = 0
                    case 2: gap = 120
                    case 3: single = true
                    default: single = false
                    }
                }
                NSLog("MERGE phase=%ld gap=%.0f single=%ld t=%.3f", phase, Double(gap), single ? 1 : 0, Date().timeIntervalSince1970)
            }
        }
    }
}

// MARK: - Toolbar / tab bar

struct ToolbarScene: View {
    let bg: String
    var body: some View {
        NavigationStack {
            BackgroundView(name: bg)
                .ignoresSafeArea()
                .navigationTitle("Title")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { } label: { Image(systemName: "chevron.left") }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button { } label: { Image(systemName: "square.and.arrow.up") }
                        Button { } label: { Image(systemName: "heart") }
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu { Button("One") {} } label: { Image(systemName: "ellipsis") }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button { } label: { Image(systemName: "folder") }
                        Button { } label: { Image(systemName: "tray") }
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button("Edit") {}
                    }
                    ToolbarSpacer(.fixed, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button { } label: { Image(systemName: "square.and.pencil") }
                    }
                }
        }
    }
}

struct TabBarScene: View {
    let bg: String
    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                NavigationStack {
                    BackgroundView(name: bg)
                        .ignoresSafeArea()
                        .navigationTitle("Home")
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { } label: { Image(systemName: "plus") }
                            }
                        }
                }
            }
            Tab("Library", systemImage: "books.vertical.fill") {
                BackgroundView(name: bg).ignoresSafeArea()
            }
            Tab("Profile", systemImage: "person.crop.circle") {
                BackgroundView(name: bg).ignoresSafeArea()
            }
            Tab(role: .search) {
                BackgroundView(name: bg).ignoresSafeArea()
            }
        }
    }
}
