import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

@main struct PixelForge: App {
    var body: some Scene { WindowGroup { Editor().preferredColorScheme(.dark) } }
}

enum Tool: Int, CaseIterable {
    case move, adjust, brush, erase, mask, lasso, clone, text, crop, hand
    var symbol: String {
        ["arrow.up.and.down.and.arrow.left.and.right","slider.horizontal.3","paintbrush.pointed","eraser","circle.lefthalf.filled","lasso","seal","textformat","crop","hand.draw"][rawValue]
    }
    var name: String {
        ["Сдвиг|Move|移动","Эффекты|Effects|效果","Кисть|Brush|画笔","Ластик|Erase|橡皮","Маска|Mask|蒙版","Лассо|Lasso|套索","Штамп|Clone|仿制","Текст|Type|文字","Кадр|Crop|裁剪","Обзор|Pan|平移"][rawValue]
    }
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context:Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[url],applicationActivities:nil)
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}

struct Editor: View {
    @StateObject var studio = Studio()
    @AppStorage("language") var language = Locale.preferredLanguages.first?.hasPrefix("ru") == true ? 0 : (Locale.preferredLanguages.first?.hasPrefix("zh") == true ? 2 : 1)
    @Environment(\.scenePhase) var phase
    @State var tool = Tool.adjust
    @State var effect = Effect.gaussian
    @State var ink = Color.indigo
    @State var width = 40.0
    @State var typeSize = 120.0
    @State var text = ""
    @State var fonts = Fonts.restore()
    @State var font = "HelveticaNeue-Bold"
    @State var showType = false
    @State var showLayers = false
    @State var showImport = false
    @State var photo: PhotosPickerItem?
    @State var replacing = true
    @State var picking = false
    @State var shared: SharedFile?
    @State var zoom = 1.0
    @State var pan = CGSize.zero
    @GestureState var magnify = 1.0
    @State var points = [CGPoint]()
    @State var source: CGPoint?
    @State var reveal = false
    @State var rotateControl = false
    @State var cropRect: CGRect?
    @State var comparing = false
    @State var movingFrom: CGSize?
    let accent = Color(red:0.54,green:0.81,blue:1)
    let panel = Color(red:0.105,green:0.11,blue:0.145)
    var size: CGSize { studio.project.size }
    func t(_ string:String) -> String {
        let parts = string.components(separatedBy:"|")
        return parts.indices.contains(language) ? parts[language] : parts[0]
    }
    func resetView() {
        zoom = 1; pan = .zero; cropRect = nil; source = nil; points = []
    }
    var body: some View {
        VStack(spacing:0) {
            header
            stage
            status
            VStack(spacing:0) {
                options.padding(.horizontal,14).frame(height:64)
                Divider()
                tools
            }.background(panel)
        }
        .background(Color(red:0.055,green:0.059,blue:0.08).ignoresSafeArea())
        .disabled(studio.busy)
        .overlay { if studio.busy { ProgressView().padding(24).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:18)) } }
        .tint(accent)
        .sheet(isPresented:$showLayers) { layersPanel.presentationDetents([.medium,.large]) }
        .sheet(isPresented:$showType) { typePanel.presentationDetents([.medium,.large]) }
        .sheet(item:$shared) { item in ShareSheet(url:item.url) }
        .photosPicker(isPresented:$picking,selection:$photo,matching:.images)
        .onChange(of:photo) { item in
            guard let item else { return }
            studio.busy = true
            Task { @MainActor in
                defer { studio.busy = false; photo = nil }
                if let data = try? await item.loadTransferable(type:Data.self) {
                    studio.load(data,replacing:replacing)
                    resetView()
                    tool = replacing ? .adjust : .move
                } else { studio.error = "Ошибка импорта|Import failed|导入失败" }
            }
        }
        .fileImporter(isPresented:$showImport,allowedContentTypes:[.item]) { result in
            if case .success(let url) = result { importFile(url) }
        }
        .alert(t("Ошибка|Error|错误"),isPresented:Binding(get:{studio.error != nil},set:{if !$0 { studio.error = nil }})) {
            Button("OK") { studio.error = nil }
        } message: { Text(t(studio.error ?? "")) }
        .onChange(of:phase) { if $0 != .active && studio.saving { studio.save(now:true) } }
        .onChange(of:studio.layer.id) { _ in source = nil; cropRect = nil }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) { _ in studio.trim() }
    }

    var header: some View {
        HStack(spacing:0) {
            Menu {
                Button { replacing = true; picking = true } label: { Label(t("Открыть фото|Open photo|打开照片"),systemImage:"photo") }
                Button { replacing = false; picking = true } label: { Label(t("Фото слоем|Place photo|添加照片层"),systemImage:"photo.on.rectangle") }
                Menu(t("Новый холст|New canvas|新建画布")) {
                    ForEach([CGSize(width:1440,height:1440),CGSize(width:1080,height:1920),CGSize(width:1920,height:1080),CGSize(width:2048,height:1536)],id:\.widthHeight) { s in
                        Button(s.widthHeight) { studio.edit { $0 = .blank(s) }; resetView() }
                    }
                }
                Button { showImport = true } label: { Label(t("Шрифт, LUT или пресет|Font, LUT or preset|字体、LUT 或预设"),systemImage:"square.and.arrow.down") }
                Picker("Language",selection:$language) {
                    Text("Русский").tag(0); Text("English").tag(1); Text("简体中文").tag(2)
                }
            } label: {
                HStack(spacing:4) {
                    Text("PixelForge").font(.headline.bold()).tracking(-0.7)
                    Image(systemName:"chevron.down").font(.caption2.bold()).foregroundColor(accent)
                }.frame(height:44)
            }.accessibilityIdentifier("document")
            Spacer()
            Button { studio.history(true); resetView() } label: { glyph("arrow.uturn.backward") }.disabled(!studio.canUndo)
            Button { studio.history(false); resetView() } label: { glyph("arrow.uturn.forward") }.disabled(!studio.canRedo)
            Button { showLayers = true } label: { glyph("square.3.layers.3d") }.accessibilityIdentifier("layers")
            Menu {
                Button("PNG") { export("png") }
                Button("JPEG • 95%") { export("jpg") }
                Button(t("Пресет эффектов|Effects preset|效果预设")) { export("pfpreset") }
            } label: { glyph("square.and.arrow.up").foregroundColor(.black).background(accent,in:RoundedRectangle(cornerRadius:13)) }
        }.buttonStyle(.plain).padding(.horizontal,14).padding(.vertical,6).background(panel)
    }
    func glyph(_ symbol:String) -> some View {
        Image(systemName:symbol).font(.system(size:18,weight:.medium)).frame(width:42,height:42).contentShape(Rectangle())
    }
    var status: some View {
        HStack {
            Button { resetView() } label: { Text(String(format:"%.0f%%",zoom*100)).foregroundColor(accent) }
            Text(size.widthHeight)
            Spacer()
            Image(systemName:studio.saving ? "clock" : "internaldrive")
            Button { showLayers = true } label: {
                Text(t("Слой|Layer|图层")+" "+studio.layer.name).lineLimit(1)
                Image(systemName:studio.layer.visible ? "chevron.up" : "eye.slash")
            }
        }.font(.caption.monospacedDigit()).foregroundColor(.secondary).padding(.horizontal,16).frame(height:32)
    }
    var tools: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:4) {
                ForEach(Tool.allCases,id:\.rawValue) { item in
                    Button {
                        tool = item
                        points = []; source = nil; cropRect = nil
                        if item == .text { showType = true }
                    } label: {
                        VStack(spacing:6) {
                            Image(systemName:item.symbol).font(.system(size:19,weight:.medium)).frame(height:23)
                            Text(t(item.name)).font(.caption2.weight(.medium))
                        }.frame(minWidth:55).padding(.horizontal,4).frame(height:57)
                            .foregroundColor(tool == item ? accent : .white.opacity(0.8))
                            .background(tool == item ? accent.opacity(0.14) : Color.clear,in:RoundedRectangle(cornerRadius:13))
                    }.accessibilityIdentifier("tool"+String(item.rawValue))
                }
            }.padding(.horizontal,10).padding(.vertical,6)
        }.fixedSize(horizontal:false,vertical:true)
    }
}
extension CGSize {
    var widthHeight:String { "\(Int(width)) × \(Int(height))" }
}
