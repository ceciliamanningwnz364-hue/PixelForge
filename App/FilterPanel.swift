import SwiftUI

extension Editor {
    var hasParameter:Bool { [.motion,.unsharp].contains(effect) }
    var intensity:Binding<Double> {
        Binding(get:{
            let value = studio.layer.effects[effect.rawValue] ?? 0
            return effect == .gaussian ? sqrt(value) : value
        },set:{ raw in
            var value = raw
            if effect == .gaussian { value = min(250,(raw*raw*10).rounded()/10) }
            if !adjusting {
                studio.checkpoint()
                adjusting = true
                if studio.project.selection != nil { studio.project.setRegion(effect) }
            }
            studio.project.current.effects[effect.rawValue] = value
            studio.render()
        })
    }
    var secondaryParameter:Binding<Double> {
        Binding(get:{
            effect == .motion ? (studio.layer.motionAngle ?? 0) : (studio.layer.unsharpRadius ?? 2)
        },set:{ value in
            if !adjusting { studio.checkpoint(); adjusting = true }
            if effect == .motion { studio.project.current.motionAngle = value }
            else { studio.project.current.unsharpRadius = value }
            studio.render()
        })
    }
    var effectReading:String {
        if editingParameter && hasParameter {
            return String(format:effect == .motion ? "%.0f°" : "%.1f px",secondaryParameter.wrappedValue)
        }
        let v = studio.layer.effects[effect.rawValue] ?? 0
        if [.gaussian,.boxBlur,.motion,.pixels,.rgb].contains(effect) { return String(format:"%.1f px",v) }
        return String(format:effect == .hue ? "%.1f°" : "%.2f",v)
    }
    var filterMenu: some View {
        Menu {
            ForEach(Effect.allCases,id:\.rawValue) { e in
                Button {
                    effect = e
                    editingParameter = false
                } label: {
                    Label(t(e.label),systemImage:e == effect ? "checkmark" : (studio.layer.effects[e.rawValue,default:0] == 0 ? "circle" : "circle.fill"))
                }
            }
        } label: {
            HStack(spacing:4) {
                Text(t(effect.label)).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName:"chevron.down").font(.caption2)
            }
        }
    }
    var filterActions:some View {
        Menu {
            if studio.project.selection != nil {
                Button(t("В пределах выделения|Use selection|使用选区")) { studio.edit { $0.setRegion(effect) } }
            }
            if studio.layer.regions?[effect.rawValue] != nil {
                Button(t("На весь слой|Apply to entire layer|应用到整个图层")) { studio.edit { $0.current.regions?[effect.rawValue] = nil } }
            }
            if effect == .zoom {
                Button(t("Центр холста|Center focus|居中")) { studio.edit { $0.current.zoomCenter = nil } }
            }
            Button(t("Сбросить эффект|Reset effect|重置效果")) { studio.edit { $0.resetEffect(effect) } }
            Button(t("Убрать LUT|Remove LUT|移除 LUT")) { studio.edit { $0.current.lut = nil } }.disabled(studio.layer.lut == nil)
            Button(t("Сбросить всё|Reset all|全部重置")) {
                studio.edit { p in
                    for e in Effect.allCases { p.resetEffect(e) }
                    p.current.lut = nil
                }
            }
            Button(t("Импорт|Import|导入")) { showImport = true }
        } label: { Image(systemName:"ellipsis.circle").font(.title3).frame(width:34,height:32) }
    }
    var filterPanel:some View {
        VStack(spacing:0) {
            HStack(spacing:6) {
                filterMenu
                if studio.layer.regions?[effect.rawValue] != nil { Image(systemName:"rectangle.dashed").font(.caption) }
                Spacer(minLength:0)
                Text(effectReading).font(.caption.monospacedDigit())
                Image(systemName:comparing ? "eye.slash" : "eye")
                    .font(.body).frame(width:34,height:32).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).onChanged { _ in
                        if !comparing { comparing = true; studio.render(omitting:effect) }
                    }.onEnded { _ in comparing = false; studio.render() })
                    .accessibilityLabel(t("Удерживайте для сравнения|Hold to compare|按住对比"))
                filterActions
            }.foregroundColor(accent)
            HStack {
                if hasParameter {
                    Button(t(editingParameter ? (effect == .motion ? "Угол|Angle|角度" : "Радиус|Radius|半径") : "Сила|Amount|强度")+" ⇄") { editingParameter.toggle() }.font(.caption)
                }
                if effect == .zoom { Text(t("Коснитесь центра|Tap focus|点按中心")).font(.caption) }
                Slider(value:editingParameter && hasParameter ? secondaryParameter : intensity,in:sliderRange,onEditingChanged:{ active in
                    if !active { adjusting = false; studio.save() }
                })
            }
        }
    }
    var sliderRange:ClosedRange<Double> {
        if editingParameter && hasParameter { return effect == .motion ? -180...180 : 0.1...100 }
        if effect == .gaussian { return 0...sqrt(250.0) }
        return effect.range
    }
}
