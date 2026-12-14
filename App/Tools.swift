import SwiftUI
import CoreImage

enum Tool:Int,CaseIterable {
    case move,adjust,brush,erase,mask,lasso,clone,text,crop,hand
    case box,oval,row,column,wand,picker,bucket,magicErase,gradient,pencil
    case blur,sharpen,dodge,burn,sponge,rectangle,ellipse,line,triangle,star,polygon,ruler,zoomIn
    case polyLasso,foreground,historyBrush,replaceColor,smudge,sampler
    var description:(String,String) {
        switch self {
        case .polyLasso:return ("point.3.connected.trianglepath.dotted","Контур|Polygon lasso|多边形套索")
        case .foreground:return ("person.crop.rectangle","Объект|Subject|主体")
        case .historyBrush:return ("clock.arrow.circlepath","Кисть истории|History brush|历史记录画笔")
        case .replaceColor:return ("paintbrush","Замена цвета|Replace color|颜色替换")
        case .smudge:return ("hand.point.up.left","Палец|Smudge|涂抹")
        case .sampler:return ("eyedropper.halffull","Эталон цвета|Color sampler|颜色取样器")
        case .move:return ("arrow.up.and.down.and.arrow.left.and.right","Сдвиг|Move|移动")
        case .adjust:return ("slider.horizontal.3","Эффекты|Effects|效果")
        case .brush:return ("paintbrush.pointed","Кисть|Brush|画笔")
        case .erase:return ("eraser","Ластик|Erase|橡皮")
        case .mask:return ("circle.lefthalf.filled","Маска|Mask|蒙版")
        case .lasso:return ("lasso","Лассо|Lasso|套索")
        case .clone:return ("seal","Штамп|Clone|仿制")
        case .text:return ("textformat","Текст|Type|文字")
        case .crop:return ("crop","Кадр|Crop|裁剪")
        case .hand:return ("hand.draw","Обзор|Hand|抓手")
        case .box:return ("rectangle.dashed","Область|Marquee|矩形选框")
        case .oval:return ("circle.dashed","Овал|Oval|椭圆选框")
        case .row:return ("minus","Строка|Row|单行")
        case .column:return ("line.diagonal","Столбец|Column|单列")
        case .wand:return ("wand.and.stars","Палочка|Wand|魔棒")
        case .picker:return ("eyedropper","Пипетка|Eyedropper|吸管")
        case .bucket:return ("paintbrush.fill","Заливка|Bucket|油漆桶")
        case .magicErase:return ("eraser.fill","Удаление по цвету|Magic eraser|魔术橡皮")
        case .gradient:return ("circle.lefthalf.filled","Градиент|Gradient|渐变")
        case .pencil:return ("pencil","Карандаш|Pencil|铅笔")
        case .blur:return ("drop","Размытие|Blur|模糊")
        case .sharpen:return ("triangle","Резкость|Sharpen|锐化")
        case .dodge:return ("sun.max","Осветлить|Dodge|减淡")
        case .burn:return ("moon.fill","Затемнить|Burn|加深")
        case .sponge:return ("circle.hexagongrid","Губка|Sponge|海绵")
        case .rectangle:return ("rectangle","Прямоугольник|Rectangle|矩形")
        case .ellipse:return ("oval","Эллипс|Ellipse|椭圆")
        case .line:return ("line.diagonal","Линия|Line|直线")
        case .triangle:return ("triangle","Треугольник|Triangle|三角形")
        case .star:return ("star","Звезда|Star|星形")
        case .polygon:return ("hexagon","Многоугольник|Polygon|多边形")
        case .ruler:return ("ruler","Линейка|Ruler|标尺")
        case .zoomIn:return ("magnifyingglass","Лупа|Zoom|缩放")
        }
    }
    var symbol:String { description.0 }
    var name:String { description.1 }
    var geometric:Bool { [.box,.oval,.row,.column,.lasso].contains(self) }
    var selectionTool:Bool { geometric || [.wand,.polyLasso,.foreground].contains(self) }
    var region:Bool { [.wand,.bucket,.magicErase].contains(self) }
    var shape:Bool { [.rectangle,.ellipse,.line,.triangle,.star,.polygon].contains(self) }
    var local:Bool { [.blur,.sharpen,.dodge,.burn,.sponge].contains(self) }
    static let groups:[[Tool]] = [
        [.move,.hand,.zoomIn,.ruler],[.adjust],[.box,.oval,.row,.column,.lasso,.polyLasso,.wand,.foreground],
        [.brush,.pencil,.picker,.sampler,.replaceColor,.historyBrush],[.erase,.magicErase],[.mask],[.bucket,.gradient],
        [.clone,.blur,.sharpen,.dodge,.burn,.sponge,.smudge],[.text],
        [.rectangle,.ellipse,.triangle,.polygon,.star,.line],[.crop]
    ]
}

func shapePath(_ tool:Tool,_ a:CGPoint,_ b:CGPoint,_ sides:Int) -> CGPath {
    let path = CGMutablePath()
    let r = CGRect(x:a.x,y:a.y,width:b.x-a.x,height:b.y-a.y).standardized
    switch tool {
    case .rectangle,.box: path.addRect(r)
    case .ellipse,.oval: path.addEllipse(in:r)
    case .triangle,.polygon,.star:
        let count = tool == .star ? 10 : (tool == .triangle ? 3 : sides)
        for i in 0..<count {
            let theta = Double(i)*2*Double.pi/Double(count)-Double.pi/2
            let radius:CGFloat = tool == .star && i%2 == 1 ? 0.225 : 0.5
            let pt = CGPoint(x:r.midX+CGFloat(cos(theta))*radius*r.width,y:r.midY+CGFloat(sin(theta))*radius*r.height)
            if i == 0 { path.move(to:pt) } else { path.addLine(to:pt) }
        }
        path.closeSubpath()
    default: path.move(to:a); path.addLine(to:b)
    }
    return path
}

extension Project {
    mutating func drawShape(_ tool:Tool,_ a:CGPoint,_ b:CGPoint,color:UIColor,secondary:UIColor,width:CGFloat,filled:Bool,sides:Int) {
        let before = current
        current.image = raster(size) { c in
            before.image.draw(at:.zero)
            c.concatenate(before.transform.inverted())
            if tool == .gradient {
                guard a != b, let ramp = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[color.cgColor,secondary.cgColor] as CFArray,locations:nil) else { return }
                let options:CGGradientDrawingOptions = [.drawsBeforeStartLocation,.drawsAfterEndLocation]
                if filled { c.drawLinearGradient(ramp,start:a,end:b,options:options) }
                else { c.drawRadialGradient(ramp,startCenter:a,startRadius:0,endCenter:a,endRadius:hypot(a.x-b.x,a.y-b.y),options:options) }
            } else {
                c.setLineWidth(width)
                c.setLineJoin(.round)
                c.setStrokeColor(color.cgColor)
                c.setFillColor(color.cgColor)
                c.addPath(shapePath(tool,a,b,sides))
                c.drawPath(using:filled && tool != .line ? .fill : .stroke)
            }
        }
    }
    mutating func retouch(_ tool:Tool,path:[CGPoint],width:CGFloat,strength:Double,boost:Bool) {
        let before = current
        guard let img = CIImage(image:before.image),let start = path.first else { return }
        let result:CIImage
        switch tool {
        case .blur: result = img.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":max(1,width/before.scale*0.15)])
        case .sharpen: result = img.clampedToExtent().applyingFilter("CISharpenLuminance",parameters:["inputSharpness":1.8])
        case .dodge,.burn: result = img.applyingFilter("CIExposureAdjust",parameters:["inputEV":tool == .dodge ? 1.5 : -1.5])
        default: result = img.applyingFilter("CIColorControls",parameters:["inputSaturation":boost ? 2 : 0])
        }
        guard let cg = Engine.context.createCGImage(result,from:img.extent) else { return }
        current.image = raster(size) { c in
            before.image.draw(at:.zero)
            c.saveGState()
            let inverse = before.transform.inverted()
            let p = start.applying(inverse)
            c.move(to:CGPoint(x:p.x+0.01,y:p.y))
            for pt in path { c.addLine(to:pt.applying(inverse)) }
            c.setLineWidth(width/before.scale)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.replacePathWithStrokedPath()
            c.clip()
            UIImage(cgImage:cg).draw(at:.zero,blendMode:.sourceAtop,alpha:strength)
            c.restoreGState()
        }
    }
}
