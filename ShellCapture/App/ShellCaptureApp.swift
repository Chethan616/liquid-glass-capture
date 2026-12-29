// A document-viewer shell built only from Apple's public SwiftUI, PencilKit,
// PDFKit and Quick Look APIs, so CI can screenshot how iPadOS 27 and macOS 27
// lay out the standard bars, sidebar, inspector, popover, sheet, find bar,
// tool picker and Quick Look. All page content is drawn by this app.
// Launch with `-scene <name>` and optionally `-orient landscape`.

import SwiftUI
import PDFKit
#if os(iOS)
import UIKit
import PencilKit
import QuickLook
#else
import AppKit
import Quartz
#endif

enum Args {
    static func value(_ key: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: key), i + 1 < a.count else { return nil }
        return a[i + 1]
    }
    static var scene: String { value("-scene") ?? "doc" }
}

@main
struct ShellCaptureApp: App {
    var body: some Scene {
        WindowGroup("Report-2026") {
            Root(scene: Args.scene)
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 760)
        .commands {
            SidebarCommands()
            ToolbarCommands()
            InspectorCommands()
            CommandMenu("Go") {
                Button("Previous Page") {}.keyboardShortcut(.upArrow, modifiers: .option)
                Button("Next Page") {}.keyboardShortcut(.downArrow, modifiers: .option)
                Button("Go to Page…") {}.keyboardShortcut("g", modifiers: [.option, .command])
            }
            CommandMenu("Tools") {
                Button("Text Selection") {}
                Button("Rectangular Selection") {}
                Divider()
                Button("Add Bookmark") {}.keyboardShortcut("d", modifiers: .command)
                Button("Show Inspector") {}.keyboardShortcut("i", modifiers: .command)
            }
        }
        #endif
    }
}

struct Root: View {
    let scene: String
    var body: some View {
        content
            .onAppear(perform: arrange)
    }

    @ViewBuilder var content: some View {
        switch scene {
        case "doc": DocShell(sidebar: false, inspector: false)
        case "doc-sidebar": DocShell(sidebar: true, inspector: false)
        case "doc-inspector": DocShell(sidebar: false, inspector: true)
        case "doc-both": DocShell(sidebar: true, inspector: true)
        case "popover": DocShell(sidebar: false, inspector: false, popover: true)
        case "sheet": DocShell(sidebar: false, inspector: false, sheet: true)
        case "find": FindShell()
        case "pdfkit": PDFShell()
        #if os(iOS)
        case "phone": PhoneShell()
        #endif
        #if os(iOS)
        case "pencil": PencilShell()
        case "quicklook": QuickLookHost()
        #else
        case "quicklook": MacQuickLookHost()
        #endif
        default: DocShell(sidebar: false, inspector: false)
        }
    }

    func arrange() {
        #if os(iOS)
        // Orientation is set by the UI test (XCUIDevice); only an explicit -orient asks here.
        if let want = Args.value("-orient"), let ws = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            let o: UIInterfaceOrientationMask = want == "landscape" ? .landscapeRight : .portrait
            ws.requestGeometryUpdate(.iOS(interfaceOrientations: o)) { _ in }
        }
        #else
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if let w = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }),
               let vf = (w.screen ?? NSScreen.main)?.visibleFrame {
                let width = min(1180, vf.width - 24), height = min(760, vf.height - 16)
                w.setFrame(NSRect(x: vf.minX + 12, y: vf.maxY - height - 8, width: width, height: height), display: true)
                w.makeKeyAndOrderFront(nil)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
        #endif
    }
}

// MARK: - Page content (drawn by this app)

let gutter = Color(red: 0.925, green: 0.925, blue: 0.94)

struct FakePage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.79)).frame(width: 260, height: 14)
                .padding(.bottom, 10)
            ForEach(0..<26, id: \.self) { k in
                RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.87))
                    .frame(height: 6)
                    .padding(.trailing, k % 4 == 3 ? 160 : 0)
            }
        }
        .padding(40)
        .frame(width: 560, height: 724, alignment: .topLeading)
        .background(Color.white)
    }
}

struct PagesView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in FakePage() }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .background(gutter)
    }
}

struct Thumb: View {
    let n: Int
    var body: some View {
        VStack(spacing: 4) {
            FakePage().scaleEffect(0.18).frame(width: 101, height: 130)
                .clipped()
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color(white: 0.8), lineWidth: 0.5))
            Text("\(n)").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - The shell: sidebar, title menu, tool group, trailing group, inspector

struct DocShell: View {
    @State private var visibility: NavigationSplitViewVisibility
    @State private var inspector: Bool
    @State private var pop: Bool
    @State private var sheet: Bool

    init(sidebar: Bool, inspector: Bool, popover: Bool = false, sheet: Bool = false) {
        _visibility = State(initialValue: sidebar ? .all : .detailOnly)
        _inspector = State(initialValue: inspector)
        _pop = State(initialValue: false)
        _sheet = State(initialValue: false)
        wantPop = popover
        wantSheet = sheet
    }
    private let wantPop: Bool
    private let wantSheet: Bool

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            List(1...8, id: \.self) { n in
                Thumb(n: n)
            }
            .navigationTitle("Pages")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 150, ideal: 190, max: 260)
            #endif
        } detail: {
            PagesView()
                .navigationTitle("Report-2026")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarRole(.editor)
                #else
                .navigationSubtitle("Page 2 of 19")
                #endif
                .toolbarTitleMenu {
                    Button("Rename…", systemImage: "pencil") {}
                    Button("Duplicate", systemImage: "plus.square.on.square") {}
                    Button("Move…", systemImage: "folder") {}
                    Button("Export…", systemImage: "square.and.arrow.up.on.square") {}
                    Divider()
                    Button("Print…", systemImage: "printer") {}
                }
                .toolbar { tools }
                .inspector(isPresented: $inspector) {
                    InspectorBody()
                        .inspectorColumnWidth(min: 240, ideal: 290, max: 360)
                }
                .sheet(isPresented: $sheet) { SheetBody() }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if wantPop { pop = true }
                if wantSheet { sheet = true }
            }
        }
    }

    @ToolbarContentBuilder var tools: some ToolbarContent {
        #if os(iOS)
        ToolbarItemGroup(placement: .secondaryAction) { toolButtons }
        #else
        ToolbarItemGroup(placement: .principal) { toolButtons }
        #endif
        ToolbarItemGroup(placement: .primaryAction) {
            Button { inspector.toggle() } label: { Label("Info", systemImage: "info") }
                .popover(isPresented: $pop) { PopoverBody() }
            Button {} label: { Label("Share", systemImage: "square.and.arrow.up") }
            Button {} label: { Label("Find", systemImage: "magnifyingglass") }
            Menu {
                Button("Go to Page…") {}
                Button("Add Bookmark") {}
                Divider()
                Button("Read Aloud") {}
            } label: { Label("More", systemImage: "ellipsis") }
        }
    }

    @ViewBuilder var toolButtons: some View {
        Button {} label: { Label("Markup", systemImage: "pencil.tip.crop.circle") }
        Button {} label: { Label("Fill & Sign", systemImage: "signature") }
        Button {} label: { Label("Select", systemImage: "rectangle.dashed") }
        Button {} label: { Label("Rotate", systemImage: "rotate.left") }
    }
}

struct InspectorBody: View {
    @State private var night = false
    @State private var size = 0.5
    @State private var layout = 0
    var body: some View {
        Form {
            Section("Document") {
                LabeledContent("Kind", value: "PDF")
                LabeledContent("Size", value: "2.4 MB")
                LabeledContent("Pages", value: "19")
            }
            Section("View") {
                Picker("Layout", selection: $layout) {
                    Text("Scroll").tag(0); Text("Single").tag(1); Text("Two").tag(2)
                }
                .pickerStyle(.segmented)
                Toggle("Night Mode", isOn: $night)
                Slider(value: $size)
            }
        }
        #if os(iOS)
        .navigationTitle("Info")
        #endif
    }
}

struct PopoverBody: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(["Report-2026.pdf", "PDF · 2.4 MB", "19 pages", "Modified today"], id: \.self) { t in
                Text(t).padding(.vertical, 10).padding(.horizontal, 16)
                Divider()
            }
        }
        .frame(width: 280)
        .presentationCompactAdaptation(.popover)
    }
}

struct SheetBody: View {
    @Environment(\.dismiss) var dismiss
    @State private var a = ""
    @State private var b = ""
    @State private var on = true
    var body: some View {
        NavigationStack {
            Form {
                Toggle("Require Password", isOn: $on)
                SecureField("Password", text: $a)
                SecureField("Verify", text: $b)
            }
            .navigationTitle("Lock PDF")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(width: 420, height: 260)
        #endif
    }
}

// MARK: - Phone layout like Preview on iPhone: top Back / title menu / More, two bottom groups

#if os(iOS)
struct PhoneShell: View {
    @State private var path: [Int] = [1]
    var body: some View {
        NavigationStack(path: $path) {
            List { NavigationLink("Report-2026", value: 1) }
                .navigationTitle("Files")
                .navigationDestination(for: Int.self) { _ in doc }
        }
    }

    var doc: some View {
        PagesView()
            .navigationTitle("Report-2026")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarTitleMenu {
                Button("Rename…", systemImage: "pencil") {}
                Button("Duplicate", systemImage: "plus.square.on.square") {}
                Button("Export…", systemImage: "square.and.arrow.up.on.square") {}
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {} label: { Label("Sidebar", systemImage: "sidebar.left") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Go to Page…") {}
                        Button("Undo") {}
                    } label: { Label("More", systemImage: "ellipsis") }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {} label: { Label("Markup", systemImage: "pencil.tip.crop.circle") }
                    Button {} label: { Label("Fill & Sign", systemImage: "signature") }
                    Button {} label: { Label("Select", systemImage: "rectangle.dashed") }
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {} label: { Label("Info", systemImage: "info") }
                    Button {} label: { Label("Share", systemImage: "square.and.arrow.up") }
                    Button {} label: { Label("Find", systemImage: "magnifyingglass") }
                }
            }
    }
}
#endif

// MARK: - Find bar (system find navigator on a text view)

struct FindShell: View {
    @State private var text = String(repeating: "The budget for the quarter covers travel, rent and the new budget lines. ", count: 60)
    @State private var finding = false
    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .findNavigator(isPresented: $finding)
                .navigationTitle("Minutes")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { finding = true } }
    }
}

// MARK: - PDFKit page view

func makePDF() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("Report-2026.pdf")
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return url }
    for _ in 0..<6 {
        ctx.beginPDFPage(nil)
        ctx.setFillColor(CGColor(gray: 0.78, alpha: 1))
        ctx.fill(CGRect(x: 60, y: 690, width: 300, height: 18))
        ctx.setFillColor(CGColor(gray: 0.86, alpha: 1))
        var y: CGFloat = 650
        for k in 0..<30 {
            ctx.fill(CGRect(x: 60, y: y, width: k % 4 == 3 ? 340 : 490, height: 7))
            y -= 18
        }
        ctx.endPDFPage()
    }
    ctx.closePDF()
    return url
}

#if os(iOS)
struct PDFRep: UIViewRepresentable {
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.document = PDFDocument(url: makePDF())
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) {}
}
#else
struct PDFRep: NSViewRepresentable {
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.document = PDFDocument(url: makePDF())
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {}
}
#endif

struct PDFShell: View {
    var body: some View {
        NavigationStack {
            PDFRep()
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Report-2026")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
        }
    }
}

// MARK: - PencilKit tool picker (iPad)

#if os(iOS)
struct PencilRep: UIViewRepresentable {
    final class Coordinator { let picker = PKToolPicker() }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> PKCanvasView {
        let c = PKCanvasView()
        c.drawingPolicy = .anyInput
        c.backgroundColor = .white
        let picker = context.coordinator.picker
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            picker.setVisible(true, forFirstResponder: c)
            picker.addObserver(c)
            _ = c.becomeFirstResponder()
        }
        return c
    }
    func updateUIView(_ v: PKCanvasView, context: Context) {}
}

struct PencilShell: View {
    var body: some View {
        NavigationStack {
            PencilRep()
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Report-2026")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {} label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                        Button {} label: { Label("More", systemImage: "ellipsis") }
                    }
                    ToolbarItem(placement: .confirmationAction) { Button("Done") {} }
                }
        }
    }
}

// MARK: - Quick Look (iPad)

final class QLHostController: UIViewController, QLPreviewControllerDataSource {
    let url = makePDF()
    private var shown = false
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !shown else { return }
        shown = true
        let q = QLPreviewController()
        q.dataSource = self
        q.modalPresentationStyle = .fullScreen
        present(q, animated: false)
    }
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        url as NSURL
    }
}

struct QuickLookHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> QLHostController { QLHostController() }
    func updateUIViewController(_ c: QLHostController, context: Context) {}
}
#else

// MARK: - Quick Look panel (Mac)

final class QLSource: NSObject, QLPreviewPanelDataSource {
    static let shared = QLSource()
    let url = makePDF()
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { 1 }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! { url as NSURL }
}

struct MacQuickLookHost: View {
    var body: some View {
        PagesView()
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    if let p = QLPreviewPanel.shared() {
                        p.dataSource = QLSource.shared
                        p.makeKeyAndOrderFront(nil)
                        p.reloadData()
                    }
                }
            }
    }
}
#endif
