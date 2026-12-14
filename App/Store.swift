import SwiftUI
import ImageIO

@propertyWrapper struct Bitmap: Codable {
    var wrappedValue: UIImage
    init(wrappedValue: UIImage) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws {
        let data = try decoder.singleValueContainer().decode(Data.self)
        guard let image = UIImage(data:data) else { throw CocoaError(.fileReadCorruptFile) }
        wrappedValue = image
    }
    func encode(to encoder: Encoder) throws {
        guard let data = wrappedValue.pngData() else { throw CocoaError(.fileWriteUnknown) }
        var container = encoder.singleValueContainer()
        try container.encode(data)
    }
}

final class Studio: ObservableObject {
    @Published var project = Project.blank(CGSize(width:1440,height:1440))
    @Published var preview: UIImage?
    @Published var error: String?
    @Published var busy = true
    @Published var saving = false
    private var undoStack = [Project]()
    private var redoStack = [Project]()
    private let renderQueue = DispatchQueue(label:"preview",qos:.userInitiated)
    private let disk = DispatchQueue(label:"autosave",qos:.utility)
    private var pendingRender: DispatchWorkItem?
    private var pendingSave: DispatchWorkItem?
    private var revision = 0
    private var version = 0
    static let path = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Draft.pforge")
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var layer: Layer { project.current }
    init() {
        disk.async {
            let exists = FileManager.default.fileExists(atPath:Self.path.path)
            let restored = try? PropertyListDecoder().decode(Project.self,from:Data(contentsOf:Self.path))
            DispatchQueue.main.async {
                if let p = restored, p.layers.indices.contains(p.selected), p.layers.allSatisfy({Layer.modes.indices.contains($0.mode) && $0.image.size == p.size}) {
                    self.project = p
                } else if exists { self.error = "Не удалось открыть проект|Cannot restore draft|无法恢复草稿" }
                self.busy = false
                self.render()
            }
        }
    }
    func render(omitting:Effect? = nil, draft:LocalFX? = nil) {
        revision += 1
        let key = revision
        var snapshot = project
        if let draft { snapshot.put(draft) }
        if let omitting { snapshot.current.effects[omitting.rawValue] = nil }
        let p = snapshot
        pendingRender?.cancel()
        let task = DispatchWorkItem {
            let result = autoreleasepool { Engine.render(p,limit:1600) }
            DispatchQueue.main.async {
                guard key == self.revision else { return }
                if let result { self.preview = result }
                else { self.error = "Ошибка обработки|Render failed|渲染失败" }
                self.pendingRender = nil
            }
        }
        pendingRender = task
        renderQueue.async(execute:task)
    }
    func save(now:Bool = false) {
        version += 1
        let key = version, p = project
        pendingSave?.cancel()
        saving = true
        let task = DispatchWorkItem {
            do {
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                try encoder.encode(p).write(to:Self.path,options:.atomic)
            } catch {
                DispatchQueue.main.async { self.error = "Не удалось сохранить|Could not save|保存失败" }
            }
            DispatchQueue.main.async {
                if key == self.version { self.saving = false; self.pendingSave = nil }
            }
        }
        pendingSave = task
        disk.asyncAfter(deadline:.now() + (now ? 0 : 0.6),execute:task)
    }
    func trim() { undoStack.removeAll(); redoStack.removeAll(); Engine.context.clearCaches(); objectWillChange.send() }
    func checkpoint() {
        undoStack.append(project)
        redoStack.removeAll()
        while undoStack.count > 1 {
            var images = Set<ObjectIdentifier>()
            var bytes = 0
            for p in undoStack + [project] {
                if let mask = p.selection?.wrappedValue, images.insert(ObjectIdentifier(mask)).inserted { bytes += Int(mask.size.width*mask.size.height)*4 }
                for layer in p.layers {
                    for fx in layer.localFX ?? [] {
                        let mask = fx.mask.wrappedValue
                        if images.insert(ObjectIdentifier(mask)).inserted { bytes += Int(mask.size.width*mask.size.height)*4 }
                    }
                    for bitmap in Array((layer.regions ?? [:]).values) + [layer.mask].compactMap({$0}) {
                        let mask = bitmap.wrappedValue
                        if images.insert(ObjectIdentifier(mask)).inserted { bytes += Int(mask.size.width*mask.size.height)*4 }
                    }
                }
                for l in p.layers where images.insert(ObjectIdentifier(l.image)).inserted {
                    bytes += Int(l.image.size.width*l.image.size.height)*4
                }
            }
            if bytes < 140_000_000 && undoStack.count <= 30 { break }
            undoStack.removeFirst()
        }
    }
    func edit(_ change:(inout Project)->Void) {
        checkpoint()
        change(&project)
        render()
        save()
    }
    func history(_ undo:Bool) {
        if undo, let p = undoStack.popLast() { redoStack.append(project); project = p }
        else if !undo, let p = redoStack.popLast() { undoStack.append(project); project = p }
        else { return }
        render()
        save()
    }
    func canAdd() -> Bool {
        let size = project.size
        guard project.layers.count < 12, size.width * size.height * CGFloat(project.layers.count+1) <= 32000000 else {
            error = "Достигнут лимит слоёв|Layer limit reached|已达到图层上限"
            return false
        }
        return true
    }
    func load(_ data:Data, replacing:Bool) {
        let options:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:3072]
        guard let source = CGImageSourceCreateWithData(data as CFData,nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else {
            error = "Не удалось прочитать фото|Cannot read photo|无法读取照片"
            return
        }
        let photo = UIImage(cgImage:cg)
        if replacing {
            edit { $0 = Project(layers:[Layer(image:photo,name:"01")]) }
        } else if canAdd() {
            let size = project.size
            let ratio = min(size.width/photo.size.width,size.height/photo.size.height)
            let w = photo.size.width*ratio, h = photo.size.height*ratio
            let image = raster(size) { _ in photo.draw(in:CGRect(x:(size.width-w)/2,y:(size.height-h)/2,width:w,height:h)) }
            edit { $0.insert(image) }
        }
    }
}
