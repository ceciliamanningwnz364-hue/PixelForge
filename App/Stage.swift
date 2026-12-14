import SwiftUI

extension Editor {
    var stage: some View {
        GeometryReader { area in
            let fit = max(0.001,min((area.size.width-24)/size.width,(area.size.height-24)/size.height))
            let scale = fit * CGFloat(min(10,max(1,zoom*Double(magnify))))
            let w = size.width*scale, h = size.height*scale
            ZStack {
                Color.black.opacity(0.001)
                ZStack {
                    Canvas { context, bounds in
                        context.fill(Path(CGRect(origin:.zero,size:bounds)),with:.color(Color(white:0.24)))
                        let tile = max(12,bounds.width/100)
                        for row in 0...Int(bounds.height/tile) {
                            for col in stride(from:row%2,through:Int(bounds.width/tile),by:2) {
                                context.fill(Path(CGRect(x:CGFloat(col)*tile,y:CGFloat(row)*tile,width:tile,height:tile)),with:.color(Color(white:0.31)))
                            }
                        }
                    }
                    if let image = studio.preview {
                        Image(uiImage:image).resizable().interpolation(.high)
                    }
                    if let selection = studio.project.selection, tool != .adjust && draft == nil {
                        Image(uiImage:selection.wrappedValue).renderingMode(.template).resizable()
                            .foregroundColor(accent.opacity(0.26))
                    }
                    if let r = cropRect,tool == .crop {
                        Rectangle().stroke(.white,style:StrokeStyle(lineWidth:2,dash:[6,3]))
                            .frame(width:r.width*scale,height:r.height*scale)
                            .position(x:r.midX*scale,y:r.midY*scale)
                    }
                    if let s = source,tool == .clone {
                        Image(systemName:"scope").foregroundColor(.white).shadow(radius:2).position(x:s.x*scale,y:s.y*scale)
                    }
                    if tool == .polyLasso && !vertices.isEmpty {
                        Path { outline in
                            outline.addLines(vertices.map { CGPoint(x:$0.x*scale,y:$0.y*scale) })
                            for v in vertices { outline.addEllipse(in:CGRect(x:v.x*scale-3,y:v.y*scale-3,width:6,height:6)) }
                        }.stroke(accent,lineWidth:2)
                    }
                    if let a = points.first,let b = points.last {
                        if tool.shape || [.box,.oval,.gradient,.ruler].contains(tool) || (tool == .foreground && !paintingSelection) {
                            Path(shapePath(tool == .foreground ? .box : tool,a,b,sides)).applying(CGAffineTransform(scaleX:scale,y:scale))
                                .stroke(accent,style:StrokeStyle(lineWidth:2,dash:[5,3]))
                        } else if paintingSelection || (!tool.region && ![.picker,.sampler,.polyLasso,.foreground].contains(tool)) {
                            Path { path in
                                path.addLines(points.map { CGPoint(x:$0.x*scale,y:$0.y*scale) })
                            }.stroke(tool == .brush || tool == .pencil ? ink : accent.opacity(0.6),style:StrokeStyle(lineWidth:tool.geometric ? 2 : width*scale,lineCap:.round,lineJoin:.round))
                        }
                    }
                }.frame(width:w,height:h).clipped().shadow(color:.black.opacity(0.4),radius:9)
                    .offset(pan)
            }.frame(width:area.size.width,height:area.size.height).clipped().contentShape(Rectangle())
                .gesture(drag(area.size,scale))
                .simultaneousGesture(MagnificationGesture().updating($magnify) { value,state,_ in state = value }.onEnded { v in
                    zoom = min(10,max(1,zoom*Double(v)))
                    if zoom == 1 { pan = .zero }
                    points = []
                })
        }
    }
    func drag(_ area:CGSize,_ factor:CGFloat) -> some Gesture {
        DragGesture(minimumDistance:0).onChanged { value in
            guard draft == nil else { return }
            guard magnify == 1 else { points = []; return }
            func pixel(_ p:CGPoint) -> CGPoint {
                CGPoint(x:(p.x-area.width/2-pan.width)/factor+size.width/2,
                        y:(p.y-area.height/2-pan.height)/factor+size.height/2)
            }
            let start = pixel(value.startLocation)
            let pt = pixel(value.location)
            let delta = value.translation
            if tool == .hand {
                if movingFrom == nil { movingFrom = pan }
                let x = max(0,(size.width*factor-area.width)/2+16)
                let y = max(0,(size.height*factor-area.height)/2+16)
                pan = CGSize(width:max(-x,min(x,(movingFrom?.width ?? 0)+delta.width)),height:max(-y,min(y,(movingFrom?.height ?? 0)+delta.height)))
            } else if tool == .crop {
                let r = CGRect(x:start.x,y:start.y,width:pt.x-start.x,height:pt.y-start.y).standardized.intersection(CGRect(origin:.zero,size:size)).integral
                cropRect = r.width >= 2 && r.height >= 2 ? r : nil
            } else if tool == .move && studio.layer.visible {
                if movingFrom == nil { movingFrom = studio.layer.offset; studio.checkpoint() }
                studio.project.current.offset = CGSize(width:(movingFrom?.width ?? 0)+delta.width/factor,height:(movingFrom?.height ?? 0)+delta.height/factor)
                studio.render()
            } else if ![.adjust,.text,.move].contains(tool) && (studio.layer.visible || tool.selectionTool || tool == .ruler || tool == .zoomIn) {
                if points.isEmpty { points.append(start) }
                points.append(pt)
            }
        }.onEnded { value in
            defer { points = []; movingFrom = nil }
            if var item = draft {
                if item.effect == .zoom {
                    let x = (value.location.x-area.width/2-pan.width)/factor+size.width/2
                    let y = (value.location.y-area.height/2-pan.height)/factor+size.height/2
                    item.center = CGPoint(x:x,y:y).applying(studio.layer.transform.inverted())
                    draft = item
                    studio.render(draft:item)
                }
                return
            }
            if tool == .move && movingFrom != nil { studio.save() }
            if tool == .adjust && effect == .zoom && magnify == 1 {
                let x = (value.location.x-area.width/2-pan.width)/factor+size.width/2
                let y = (value.location.y-area.height/2-pan.height)/factor+size.height/2
                let pt = CGPoint(x:x,y:y).applying(studio.layer.transform.inverted())
                if studio.project.bounds.contains(pt) { studio.edit { $0.current.zoomCenter = pt } }
            }
            applyPath()
        }
    }

    func control(_ binding:Binding<Double>,_ range:ClosedRange<Double>,tracked:Bool = true) -> some View {
        HStack(spacing:6) {
            Slider(value:binding,in:range,onEditingChanged:{ editing in
                if tracked {
                    if editing { studio.checkpoint() } else { studio.save() }
                }
            })
            Text(String(format:range.upperBound > 10 ? "%.0f" : "%.2f",binding.wrappedValue))
                .monospacedDigit().font(.caption).frame(width:44).foregroundColor(accent)
        }
    }
    func property(_ key:WritableKeyPath<Layer,Double>) -> Binding<Double> {
        Binding(get:{studio.layer[keyPath:key]},set:{studio.project.current[keyPath:key] = $0; studio.render()})
    }
    @ViewBuilder var options: some View {
        HStack(spacing:8) {
            switch tool {
            case .adjust: filterPanel
            case .move:
                Button(t(rotateControl ? "Угол|Angle|角度" : "Размер|Scale|缩放")+" ⇄") { rotateControl.toggle() }
                if rotateControl { control(property(\.angle),-180...180) }
                else { control(property(\.scale),0.05...4) }
                Button { studio.edit { $0.current.offset = .zero; $0.current.angle = 0; $0.current.scale = 1 } } label: { glyph("arrow.counterclockwise") }
            case .brush,.pencil,.erase,.mask,.clone:
                if tool == .brush || tool == .pencil { ColorPicker("",selection:$ink).labelsHidden() }
                if tool == .mask {
                    Button(t(reveal ? "Вернуть|Reveal|显示" : "Скрыть|Hide|隐藏")) { reveal.toggle() }
                    Button { studio.edit { $0.current.mask = nil } } label: { Image(systemName:"trash") }
                }
                if tool == .clone {
                    Button(t(source == nil ? "Укажите источник|Tap source|点按取样" : "Новый источник|Resample|重新取样")) { source = nil }
                }
                control($width,1...450,tracked:false)
            case .text:
                Button { showType = true } label: { Label(t("Добавить текст|Add text|添加文字"),systemImage:"plus") }
                Spacer()
                Button(t("Импорт|Import|导入")) { showImport = true }
            case .crop:
                Button { studio.edit { $0.reframe(CGRect(origin:.zero,size:$0.size),rotate:true) }; resetView() } label: { glyph("rotate.right") }
                Text(cropRect?.size.widthHeight ?? t("Выделите рамку|Drag a frame|拖动选框"))
                Spacer()
                Button { if let r = cropRect { studio.edit { $0.reframe(r) }; resetView() } } label: { glyph("checkmark.circle.fill") }.disabled(cropRect == nil)
            case .hand:
                Text(t("Разведите пальцы для увеличения|Pinch to zoom|双指缩放"))
                Spacer()
                Button("100%") { resetView() }
            default: extraOptions
            }
        }.font(.subheadline.weight(.medium))
    }
}
