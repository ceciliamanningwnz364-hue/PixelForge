import SwiftUI

extension Editor {
    func activate(_ item:Tool) {
        vertices = []
        tool = item
        paintingSelection = false
        points = []; source = nil; cropRect = nil; movingFrom = nil
        if item == .text { showType = true }
    }
    var toolMenu:some View {
        Menu {
            ForEach(Tool.groups.indices,id:\.self) { i in
                Section {
                    ForEach(Tool.groups[i],id:\.rawValue) { item in
                        Button { activate(item) } label: { Label(t(item.name),systemImage:item.symbol) }
                    }
                }
            }
        } label: { glyph("square.grid.2x2").foregroundColor(accent) }
    }
    var selectionMenu:some View {
        Menu {
            Picker(t("Режим|Mode|模式"),selection:$combine) {
                ForEach(CombineMode.allCases,id:\.rawValue) { mode in Text(t(mode.name)).tag(mode) }
            }
            Button(t("Выделить всё|Select all|全选")) { studio.edit { $0.selection = nil; $0.invertSelection() } }
            Button(t("Инвертировать|Invert|反选")) { studio.edit { $0.invertSelection() } }
            if let mask = studio.project.selection?.wrappedValue {
                Button(t("Снять выделение|Deselect|取消选择")) { studio.edit { $0.selection = nil } }
                Button(t("Создать маску|Layer mask|创建蒙版")) {
                    studio.edit { p in
                        let local = p.inLayer(mask)
                        p.current.mask = Bitmap(wrappedValue:local)
                        p.selection = nil
                    }
                    activate(.mask)
                }
                Button(t("На новый слой|Layer via copy|通过拷贝的图层")) {
                    guard studio.canAdd() else { return }
                    studio.edit { p in
                        let img = p.inCanvas(p.current.image)
                        let copy = raster(p.size) { _ in
                            img.draw(at:.zero)
                            mask.draw(at:.zero,blendMode:.destinationIn,alpha:1)
                        }
                        p.selection = nil
                        p.insert(copy)
                    }
                    activate(.move)
                }
                Button(t("Залить|Fill|填充")) {
                    studio.edit { p in p.cutout(p.inLayer(mask),color:UIColor(ink)) }
                }
                Button(t("Очистить|Clear|清除")) {
                    studio.edit { p in p.cutout(p.inLayer(mask),color:nil) }
                }
            }
        } label: { Image(systemName:"rectangle.dashed").frame(width:34,height:40).foregroundColor(accent) }
    }
    @ViewBuilder var extraOptions:some View {
        if tool == .foreground {
            subjectOptions
        } else if tool == .polyLasso {
            Text(t("Касайтесь вершин|Tap vertices|点按顶点")+" · "+String(vertices.count))
            Spacer()
            Button { if !vertices.isEmpty { vertices.removeLast() } } label: { glyph("arrow.uturn.backward") }
            Button { closePolygon() } label: { glyph("checkmark.circle.fill") }.disabled(vertices.count < 3)
        } else if tool == .historyBrush {
            Button(t(baseline == nil ? "Снимок|Snapshot|快照" : "Обновить|Resample|更新")) { baseline = studio.layer.image }
            control($width,1...450,tracked:false)
        } else if tool == .sampler {
            if samples.isEmpty { Text(t("Коснитесь до 4 точек|Tap up to 4 points|点按最多四个点")) }
            else {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack { ForEach(samples.indices,id:\.self) { i in Text(samples[i]).font(.caption.monospaced()) } }
                }
                Button { samples = [] } label: { glyph("trash") }
            }
        } else if tool.geometric {
            Text(t(tool.name))
            Spacer()
            Picker("",selection:$combine) {
                ForEach(CombineMode.allCases,id:\.rawValue) { mode in Text(t(mode.name)).tag(mode) }
            }
            ColorPicker("",selection:$ink).labelsHidden()
        } else if tool.region {
            if tool == .bucket { ColorPicker("",selection:$ink).labelsHidden() }
            Menu {
                Toggle(t("Смежные|Contiguous|连续"),isOn:$connected)
                Toggle(t("Все слои|All layers|所有图层"),isOn:$sampleAll)
            } label: { Text(t("Допуск|Tolerance|容差")+" ⌄") }
            control($tolerance,0...255,tracked:false)
        } else if tool.local || tool == .smudge || tool == .replaceColor {
            if tool == .replaceColor { ColorPicker("",selection:$ink).labelsHidden() }
            VStack(spacing:0) {
                HStack {
                    Text(t("Размер|Size|大小")).frame(width:78,alignment:.leading)
                    control($width,1...450,tracked:false)
                }
                HStack {
                    if tool == .sponge {
                        Button(boost ? "+" : "−") { boost.toggle() }.frame(width:78)
                    } else { Text(t("Сила|Strength|强度")).frame(width:78,alignment:.leading) }
                    control($strength,1...100,tracked:false)
                }
            }.font(.caption)
        } else if tool == .picker {
            ColorPicker("",selection:$ink).labelsHidden()
            Toggle(t("Все слои|All layers|所有图层"),isOn:$sampleAll)
        } else if tool == .gradient {
            ColorPicker("",selection:$ink).labelsHidden()
            Button { let old = ink; ink = secondaryInk; secondaryInk = old } label: { glyph("arrow.left.arrow.right") }
            ColorPicker("",selection:$secondaryInk).labelsHidden()
            Spacer()
            Button(t(linear ? "Линейный|Linear|线性" : "Радиальный|Radial|径向")) { linear.toggle() }
        } else if tool.shape {
            ColorPicker("",selection:$ink).labelsHidden()
            if tool != .line {
                Button(t(filled ? "Заливка|Fill|填充" : "Контур|Stroke|描边")) { filled.toggle() }
            }
            if !filled || tool == .line { control($width,1...200,tracked:false) }
            if tool == .polygon {
                Menu(String(sides)+" ⌄") { ForEach(3...12,id:\.self) { n in Button(String(n)) { sides = n } } }
            }
        } else if tool == .ruler {
            Text(measurement.isEmpty ? t("Проведите линию|Draw a line|绘制直线") : measurement).monospacedDigit()
        } else if tool == .zoomIn {
            Button { zoom = max(1,zoom/2); pan = .zero } label: { glyph("minus.magnifyingglass") }
            Button("100%") { resetView() }
            Button { zoom = min(10,zoom*2) } label: { glyph("plus.magnifyingglass") }
        }
    }

    func applyPath() {
        let path = points
        guard let a = path.first, let b = path.last else { return }
        let p = studio.project
        let tool = self.tool
        if tool == .polyLasso { vertices.append(b); return }
        if tool == .foreground {
            if paintingSelection {
                studio.edit { $0.refine(path,width:width,subtract:removeStroke) }
            } else {
                let inverse = p.current.transform.inverted()
                let rect = CGRect(x:a.x,y:a.y,width:b.x-a.x,height:b.y-a.y).standardized
                let area = rect.applying(inverse)
                if #available(iOS 17.0, *) {
                    if rect.width > size.width*0.025 && rect.height > size.height*0.025 {
                        selectForeground(.box(area))
                    } else { selectForeground(.tap(b.applying(inverse))) }
                } else if let mask = p.marquee(.box,path) {
                    studio.edit { $0.select(mask,mode:combine) }
                } else { studio.error = "На iOS 16 используйте рамку, лассо или кисть|Use a box, lasso or brush on iOS 16|iOS 16 请用选框、套索或画笔" }
            }
            return
        }
        if tool == .historyBrush && baseline == nil {
            studio.error = "Сначала создайте снимок слоя|Take a layer snapshot first|请先创建图层快照"
            return
        }
        if tool.geometric {
            let mask = p.marquee(tool,path)
            studio.edit { project in
                if let mask { project.select(mask,mode:combine) }
                else { project.selection = nil }
            }
            return
        }
        if tool == .zoomIn {
            zoom = min(10,zoom*2)
            return
        }
        if tool == .ruler {
            measurement = String(format:"%.1f px    %.1f°",hypot(b.x-a.x,b.y-a.y),atan2(a.y-b.y,b.x-a.x)*180/CGFloat.pi)
            return
        }
        if tool == .clone && source == nil { source = a; return }
        let color = UIColor(ink), second = UIColor(secondaryInk)
        let all = sampleAll || tool == .sampler, connected = self.connected, threshold = Int(tolerance), mode = combine
        if tool.region || tool == .picker || tool == .sampler {
            let location = all ? b : b.applying(p.current.transform.inverted())
            studio.busy = true
            DispatchQueue.global(qos:.userInitiated).async {
                let image:UIImage? = all ? Engine.render(p) : p.current.image
                let pixels = image.flatMap { Pixels($0) }
                let sampled = pixels?.sample(location)
                let region = tool.region ? pixels?.region(at:location,tolerance:threshold,connected:connected) : nil
                DispatchQueue.main.async {
                    studio.busy = false
                    if tool == .sampler, let sampled {
                        var r:CGFloat = 0, g:CGFloat = 0, b:CGFloat = 0, a:CGFloat = 0
                        sampled.getRed(&r,green:&g,blue:&b,alpha:&a)
                        if samples.count == 4 { samples.removeFirst() }
                        samples.append(String(format:"#%02X%02X%02X",Int(r*255),Int(g*255),Int(b*255)))
                    } else if tool == .picker {
                        if let sampled { ink = Color(uiColor:sampled) }
                    } else if let region {
                        studio.edit { project in
                            if tool == .wand {
                                let area = all ? region : p.inCanvas(region)
                                project.select(area,mode:mode)
                            } else {
                                project.cutout(all ? p.inLayer(region) : region,color:tool == .bucket ? color : nil)
                                project.constrain(p.current.image)
                            }
                        }
                    }
                }
            }
            return
        }
        studio.edit { project in
            switch tool {
            case .brush,.erase,.pencil: project.paint(path,width:width,color:color,erase:tool == .erase,pencil:tool == .pencil)
            case .smudge,.replaceColor,.historyBrush:
                project.detailBrush(tool,path:path,width:width,strength:strength/100,color:color,history:baseline)
            case .mask: project.maskStroke(path,width:width,reveal:reveal); return
            case .clone: if let source { project.clone(path,source:source,width:width) }
            default:
                if tool.local { project.retouch(tool,path:path,width:width,strength:strength/100,boost:boost) }
                else if tool.shape || tool == .gradient {
                    project.drawShape(tool,a,b,color:color,secondary:second,width:width,filled:tool == .gradient ? linear : filled,sides:sides)
                } else { return }
            }
            project.constrain(p.current.image)
        }
    }
}
