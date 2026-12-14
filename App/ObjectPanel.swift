import SwiftUI

enum LocalControl:CaseIterable {
    case amount,feather,opacity,angle,radius
    var label:String {
        switch self {
        case .amount:return "Сила|Amount|强度"
        case .feather:return "Растушёвка|Feather|羽化"
        case .opacity:return "Непрозрачность|Opacity|不透明度"
        case .angle:return "Угол|Angle|角度"
        case .radius:return "Радиус|Radius|半径"
        }
    }
}

extension Editor {
    func beginLocal(_ item:LocalFX) {
        guard studio.layer.visible && studio.layer.opacity > 0 else {
            studio.error = "Слой скрыт|Layer is hidden|图层已隐藏"
            return
        }
        var copy = item
        copy.enabled = true
        localControl = .amount
        draft = copy
        comparing = false
        studio.render(draft:copy)
    }
    func newLocal(_ kind:Effect) {
        guard let item = studio.project.selectedFilter(kind) else { return }
        beginLocal(item)
    }
    func finishLocal(_ apply:Bool) {
        guard let item = draft else { return }
        draft = nil
        comparing = false
        if apply {
            studio.edit { project in project.put(item); project.selection = nil }
            combine = .replace
            paintingSelection = false
            activate(.foreground)
        } else { studio.render() }
    }
    var selectedActions:some View {
        HStack(spacing:10) {
            selectionMenu
            Button { newLocal(.gaussian) } label: {
                Label(t("Размыть|Blur|模糊"),systemImage:"drop.fill")
            }.buttonStyle(.borderedProminent).foregroundColor(.black).accessibilityIdentifier("blurObject")
            Menu {
                ForEach(Effect.allCases,id:\.rawValue) { e in
                    Button(t(e.label)) { newLocal(e) }
                }
            } label: { Text(t("Эффекты|Effects|效果")+" ⌄") }
            Spacer(minLength:0)
            Button {
                activate(.foreground)
                paintingSelection = true
            } label: { Image(systemName:"paintbrush.pointed").frame(width:32,height:40) }
            Button { studio.edit { $0.selection = nil } } label: { Image(systemName:"xmark.circle").frame(width:30,height:40) }
        }.font(.subheadline.weight(.semibold)).padding(.horizontal,12).frame(height:46)
    }
    var subjectOptions:some View {
        HStack {
            if paintingSelection {
                Button { paintingSelection = false } label: { glyph("viewfinder") }
                Button { removeStroke.toggle() } label: { glyph(removeStroke ? "minus.circle" : "plus.circle") }
                control($width,1...450,tracked:false)
            } else {
                VStack(alignment:.leading,spacing:4) {
                    Text(t("Коснитесь объекта или обведите рамкой|Tap an object or drag a box|轻点对象或拖出选框"))
                        .font(.caption.weight(.medium)).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button(t("Лассо|Lasso|套索")) { activate(.lasso) }
                        Button(t("Кисть|Brush|画笔")) { paintingSelection = true; removeStroke = false }
                        if #available(iOS 17.0, *) {
                            Button(t("Все объекты|All subjects|所有主体")) { selectForeground(.all) }
                        }
                    }.font(.caption.bold())
                }
                Spacer(minLength:0)
                Menu {
                    ForEach(CombineMode.allCases,id:\.rawValue) { m in
                        Button(t(m.name)) { combine = m }
                    }
                } label: { Text(t(combine.name)+" ⌄").font(.caption) }
            }
        }
    }
    var stackMenu:some View {
        Menu {
            ForEach(Array((studio.layer.localFX ?? []).enumerated()),id:\.element.id) { index,item in
                Menu((item.enabled ? "● " : "○ ")+String(index+1)+" · "+t(item.effect.label)) {
                    Button(t("Изменить|Edit|编辑")) { beginLocal(item) }
                    Button(t("Загрузить выделение|Load selection|载入选区")) {
                        studio.edit { p in
                            let mask = p.inCanvas(item.mask.wrappedValue)
                            p.selection = Bitmap(wrappedValue:mask)
                        }
                        activate(.foreground)
                    }
                    Button(t(item.enabled ? "Скрыть|Hide|隐藏" : "Показать|Show|显示")) {
                        studio.edit { $0.current.localFX?[index].enabled.toggle() }
                    }
                    Button(t("Раньше|Earlier|提前")) {
                        studio.edit { $0.current.localFX?.swapAt(index,index-1) }
                    }.disabled(index == 0)
                    Button(t("Позже|Later|推后")) {
                        studio.edit { $0.current.localFX?.swapAt(index,index+1) }
                    }.disabled(index+1 >= (studio.layer.localFX?.count ?? 0))
                    Button(t("Удалить|Delete|删除"),role:.destructive) {
                        studio.edit { $0.current.localFX?.remove(at:index) }
                    }
                }
            }
        } label: { Text("ƒx "+String(studio.layer.localFX?.count ?? 0)).bold().foregroundColor(accent).padding(7) }
    }
    func localRange(_ item:LocalFX) -> ClosedRange<Double> {
        switch localControl {
        case .amount:return item.effect == .gaussian ? 0...sqrt(250.0) : item.effect.range
        case .opacity:return 0...1
        case .angle:return -180...180
        case .feather:return 0...80
        case .radius:return 0.1...100
        }
    }
    func localValue(_ item:LocalFX) -> Double {
        switch localControl {
        case .amount:return item.value
        case .opacity:return item.opacity
        case .angle:return item.angle
        case .feather:return item.feather
        case .radius:return item.radius
        }
    }
    func localBinding(_ item:LocalFX) -> Binding<Double> {
        let quadratic = item.effect == .gaussian && localControl == .amount
        return Binding(get:{
            let v = localValue(draft ?? item)
            return quadratic ? sqrt(max(0,v)) : v
        },set:{ raw in
            guard var changed = draft else { return }
            switch localControl {
            case .amount:changed.value = quadratic ? min(250,(raw*raw*10).rounded()/10) : raw
            case .opacity:changed.opacity = raw
            case .angle:changed.angle = raw
            case .feather:changed.feather = raw
            case .radius:changed.radius = raw
            }
            draft = changed
            studio.render(draft:changed)
        })
    }
    func draftControls(_ item:LocalFX) -> some View {
        VStack(spacing:6) {
            HStack {
                Button(t("Отмена|Cancel|取消")) { finishLocal(false) }
                Spacer()
                Text(t(item.effect.label)).lineLimit(1).minimumScaleFactor(0.7).bold()
                Spacer()
                Button(t("Готово|Done|完成")) { finishLocal(true) }.buttonStyle(.borderedProminent).foregroundColor(.black)
            }
            HStack {
                ForEach(LocalControl.allCases,id:\.self) { part in
                    if (part != .angle || item.effect == .motion) && (part != .radius || item.effect == .unsharp) {
                        Button {
                            localControl = part
                        } label: {
                            Text(t(part == .amount && item.effect == .gaussian ? LocalControl.radius.label : part.label))
                                .font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
                                .foregroundColor(localControl == part ? accent : .secondary)
                                .padding(.horizontal,6).frame(height:32)
                                .background(localControl == part ? accent.opacity(0.15) : Color.clear,in:Capsule())
                        }
                    }
                }
            }
            HStack {
                Image(systemName:comparing ? "eye.slash" : "eye").frame(width:38,height:40).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).onChanged { _ in
                        guard !comparing else { return }
                        comparing = true
                        var hidden = item
                        hidden.enabled = false
                        studio.render(draft:hidden)
                    }.onEnded { _ in comparing = false; studio.render(draft:draft) })
                Slider(value:localBinding(item),in:localRange(item))
                Text(String(format:"%.2f",localValue(item))).font(.caption.monospacedDigit()).frame(width:58)
            }
        }.font(.subheadline).padding(.horizontal,14).padding(.vertical,8).background(panel)
    }
}
