import SwiftUI

extension Editor {
    var layersPanel: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Menu {
                            ForEach(Layer.names.indices,id:\.self) { i in
                                Button(t(Layer.names[i])) { studio.edit { $0.current.mode = i } }
                            }
                        } label: { Text(t(Layer.names[studio.layer.mode])+" ⌄") }
                        control(property(\.opacity),0...1)
                    }
                    if let lut = studio.layer.lut { Text("LUT · "+lut.name).font(.caption) }
                } header: { Text(t("Наложение и непрозрачность|Blend and opacity|混合与不透明度")) }
                Section {
                    ForEach(Array(studio.project.layers.reversed())) { layer in
                        HStack {
                            Button {
                                guard let i = studio.project.layers.firstIndex(where:{$0.id == layer.id}) else { return }
                                studio.edit { $0.layers[i].visible.toggle() }
                            } label: { glyph(layer.visible ? "eye" : "eye.slash") }
                            Image(uiImage:layer.image).resizable().scaledToFit().frame(width:48,height:48).background(Color.gray.opacity(0.2)).cornerRadius(6)
                            if let mask = layer.mask {
                                Image(uiImage:mask.wrappedValue).resizable().scaledToFit().frame(width:36,height:36).background(Color.black).cornerRadius(4)
                            }
                            Text(layer.name).lineLimit(1)
                            Spacer()
                            if layer.id == studio.layer.id { Image(systemName:"checkmark.circle.fill").foregroundColor(accent) }
                        }.contentShape(Rectangle()).onTapGesture {
                            if let i = studio.project.layers.firstIndex(where:{$0.id == layer.id}) {
                                studio.project.selected = i
                                studio.save()
                            }
                        }.listRowBackground(layer.id == studio.layer.id ? accent.opacity(0.15) : panel)
                    }
                }
            }.buttonStyle(.borderless)
            .safeAreaInset(edge:.bottom) {
                HStack {
                    Button {
                        if studio.canAdd() {
                            let empty = raster(size) { _ in }
                            studio.edit { $0.insert(empty) }
                        }
                    } label: { glyph("plus") }
                    Button {
                        if studio.canAdd() {
                            var copy = studio.layer
                            copy.id = UUID()
                            copy.name += " +"
                            studio.edit { p in p.selected += 1; p.layers.insert(copy,at:p.selected) }
                        }
                    } label: { glyph("square.on.square") }
                    Spacer()
                    ForEach([1,-1],id:\.self) { direction in
                        Button {
                            studio.edit { p in
                                p.layers.swapAt(p.selected,p.selected+direction)
                                p.selected += direction
                            }
                        } label: { glyph(direction == 1 ? "arrow.up" : "arrow.down") }
                            .disabled(!studio.project.layers.indices.contains(studio.project.selected+direction))
                    }
                    Button(role:.destructive) {
                        studio.edit { p in
                            p.layers.remove(at:p.selected)
                            p.selected = max(0,p.selected-1)
                        }
                    } label: { glyph("trash") }.disabled(studio.project.layers.count < 2)
                }.padding(.horizontal).background(.ultraThinMaterial)
            }
            .navigationTitle(t("Слои|Layers|图层")).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(t("Готово|Done|完成")) { showLayers = false } }
        }
    }

    var typePanel: some View {
        NavigationStack {
            Form {
                TextField(t("Введите текст|Enter text|输入文字"),text:$text,axis:.vertical)
                    .font(.custom(font,size:28)).foregroundColor(ink)
                Picker(t("Шрифт|Font|字体"),selection:$font) {
                    ForEach(fonts + ["HelveticaNeue-Bold","AvenirNext-Regular","Georgia","Menlo-Bold","Didot","Futura-Bold","MarkerFelt-Wide"].filter { !fonts.contains($0) },id:\.self) { face in
                        Text(face).font(.custom(face,size:16)).tag(face)
                    }
                }
                ColorPicker(t("Цвет|Color|颜色"),selection:$ink)
                control($typeSize,8...600,tracked:false)
                Text(t("После добавления текст станет растровым слоем.|Text is rasterized when added.|添加后文字将栅格化。")).font(.caption).foregroundColor(.secondary)
            }
            .navigationTitle(t("Текст|Type|文字")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(t("Отмена|Cancel|取消")) { showType = false } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(t("Добавить|Add|添加")) { placeText() }.disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
    func placeText() {
        showType = false
        guard studio.canAdd() else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs:[NSAttributedString.Key:Any] = [.font:UIFont(name:font,size:typeSize) ?? UIFont.boldSystemFont(ofSize:typeSize),.foregroundColor:UIColor(ink),.paragraphStyle:paragraph]
        let str = NSAttributedString(string:text,attributes:attrs)
        let box = str.boundingRect(with:CGSize(width:size.width,height:.greatestFiniteMagnitude),options:[.usesLineFragmentOrigin,.usesFontLeading],context:nil)
        let bitmap = raster(size) { _ in
            str.draw(with:CGRect(x:0,y:(size.height-box.height)/2,width:size.width,height:ceil(box.height)+2),options:[.usesLineFragmentOrigin,.usesFontLeading],context:nil)
        }
        studio.edit { $0.insert(bitmap,name:String(text.prefix(24))) }
        text = ""; tool = .move
    }
    func importFile(_ url:URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            guard let count = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,count <= 24_000_000 else { throw CocoaError(.fileReadTooLarge) }
            let data = try Data(contentsOf:url)
            switch url.pathExtension.lowercased() {
            case "ttf","otf":
                font = try Fonts.register(data,save:true)
                if !fonts.contains(font) { fonts.insert(font,at:0) }
                tool = .text
                showType = true
            case "cube":
                let cube = try Cube(String(decoding:data,as:UTF8.self),name:url.lastPathComponent)
                studio.edit { $0.current.lut = cube }
                tool = .adjust
            case "pfpreset":
                let preset = try JSONDecoder().decode(Preset.self,from:data)
                let fx = try preset.checked()
                studio.edit { p in
                    p.current.effects = fx
                    p.current.motionAngle = preset.motionAngle
                    p.current.unsharpRadius = preset.unsharpRadius
                    p.current.zoomCenter = nil
                    p.current.regions = nil
                    if p.selection != nil {
                        for e in Effect.allCases where fx[e.rawValue,default:0] != 0 { p.setRegion(e) }
                    }
                }
                tool = .adjust
            default: throw CocoaError(.fileReadUnknown)
            }
        } catch { studio.error = "Проверьте файл (TTF, OTF, CUBE, PFPRESET до 24 МБ)|Check file (TTF, OTF, CUBE, PFPRESET up to 24 MB)|请检查文件（TTF、OTF、CUBE、PFPRESET，最大 24 MB）" }
    }
    func export(_ ext:String) {
        let p = studio.project
        studio.busy = true
        DispatchQueue.global(qos:.userInitiated).async {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("PixelForge-"+UUID().uuidString+"."+ext)
            do {
                let data:Data?
                if ext == "pfpreset" { data = try JSONEncoder().encode(Preset(effects:p.current.effects,motionAngle:p.current.motionAngle,unsharpRadius:p.current.unsharpRadius)) }
                else if let image = Engine.render(p) {
                    if ext == "png" { data = image.pngData() }
                    else {
                        data = raster(p.size) { c in
                            c.setFillColor(UIColor.white.cgColor)
                            c.fill(CGRect(origin:.zero,size:p.size))
                            image.draw(at:.zero)
                        }.jpegData(compressionQuality:0.95)
                    }
                } else { data = nil }
                guard let data else { throw CocoaError(.fileWriteUnknown) }
                try data.write(to:url,options:.atomic)
                DispatchQueue.main.async { studio.busy = false; shared = SharedFile(url:url) }
            } catch {
                DispatchQueue.main.async { studio.busy = false; studio.error = "Ошибка экспорта|Export failed|导出失败" }
            }
        }
    }
}
