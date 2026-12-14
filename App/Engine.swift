import UIKit
import CoreImage

enum Effect: Int, CaseIterable, Codable {
    case gaussian, motion, zoom, exposure, brightness, contrast, saturation, warmth, hue, highlights, shadows, sharpness, bloom, vignette, sepia, mono, invert, pixels, rgb, boxBlur, unsharp, noiseReduction
    var label: String {
        ["Размытие по Гауссу|Gaussian blur|高斯模糊","В движении|Motion blur|动感模糊","Радиальное|Zoom blur|缩放模糊","Экспозиция|Exposure|曝光","Яркость|Brightness|亮度","Контраст|Contrast|对比度","Насыщенность|Saturation|饱和度","Температура|Temperature|色温","Тон|Hue|色相","Света|Highlights|高光","Тени|Shadows|阴影","Резкость|Sharpen|锐化","Свечение|Bloom|辉光","Виньетка|Vignette|暗角","Сепия|Sepia|褐色","Чёрно-белый|Monochrome|黑白","Инверсия|Invert|反色","Мозаика|Pixelate|像素化","Сдвиг RGB|RGB split|色差","Размытие по рамке|Box blur|方框模糊","Контурная резкость|Unsharp mask|USM 锐化","Подавление шума|Noise reduction|降噪"][rawValue]
    }
    var range: ClosedRange<Double> {
        switch self {
        case .gaussian: return 0...250
        case .unsharp: return 0...5
        case .motion,.zoom,.pixels,.rgb,.boxBlur: return 0...80
        case .exposure: return -4...4
        case .brightness,.warmth,.contrast,.saturation,.shadows: return -1...1
        case .hue: return -180...180
        case .sharpness,.vignette: return 0...2
        default: return 0...1
        }
    }
}

struct Layer: Identifiable, Codable {
    var id = UUID()
    @Bitmap var image: UIImage
    var name: String
    var mask: Bitmap?
    var lut: Cube?
    var visible = true
    var opacity = 1.0
    var mode = 0
    var offset = CGSize.zero
    var scale = 1.0
    var angle = 0.0
    var effects = [Int:Double]()
    var regions: [Int:Bitmap]?
    var localFX:[LocalFX]?
    var motionAngle: Double?
    var zoomCenter: CGPoint?
    var unsharpRadius: Double?
    static let modes = ["CISourceOverCompositing","CIMultiplyBlendMode","CIScreenBlendMode","CIOverlayBlendMode","CISoftLightBlendMode","CIHardLightBlendMode","CIDifferenceBlendMode","CIDarkenBlendMode","CILightenBlendMode","CIColorDodgeBlendMode"]
    static let names = ["Обычный|Normal|正常","Умножение|Multiply|正片叠底","Экран|Screen|滤色","Перекрытие|Overlay|叠加","Мягкий свет|Soft light|柔光","Жёсткий свет|Hard light|强光","Разница|Difference|差值","Темнее|Darken|变暗","Светлее|Lighten|变亮","Осветление основы|Color dodge|颜色减淡"]
    var transform: CGAffineTransform {
        let c = image.size
        return CGAffineTransform(translationX:c.width/2+offset.width,y:c.height/2+offset.height)
            .rotated(by:angle * .pi / 180).scaledBy(x:scale,y:scale)
            .translatedBy(x:-c.width/2,y:-c.height/2)
    }
}

struct Project: Codable {
    var layers: [Layer]
    var selected = 0
    var selection: Bitmap?
    var size: CGSize { layers[0].image.size }
    var current: Layer {
        get { layers[selected] }
        set { layers[selected] = newValue }
    }
    static func blank(_ size: CGSize) -> Project {
        Project(layers:[Layer(image:raster(size) { c in
            c.setFillColor(UIColor.white.cgColor)
            c.fill(CGRect(origin:.zero,size:size))
        },name:"01")])
    }
    mutating func insert(_ image: UIImage, name: String? = nil) {
        selected += 1
        layers.insert(Layer(image:image,name:name ?? String(format:"%02d",layers.count+1)),at:selected)
    }
    mutating func paint(_ points:[CGPoint], width:CGFloat, color:UIColor, erase:Bool,pencil:Bool = false) {
        guard !points.isEmpty else { return }
        let l = current
        let inverse = l.transform.inverted()
        current.image = raster(size) { c in
            l.image.draw(at:.zero)
            c.setShouldAntialias(!pencil)
            let path = CGMutablePath()
            let start = points[0].applying(inverse)
            path.move(to:start)
            for p in points.dropFirst() { path.addLine(to:p.applying(inverse)) }
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setLineWidth(width/l.scale)
            c.setStrokeColor(color.cgColor)
            c.setFillColor(color.cgColor)
            if erase { c.setBlendMode(.clear) }
            if points.allSatisfy({$0 == points[0]}) {
                let r = width/l.scale/2
                c.fillEllipse(in:CGRect(x:start.x-r,y:start.y-r,width:2*r,height:2*r))
            } else {
                c.addPath(path)
                c.strokePath()
            }
        }
    }
    mutating func reframe(_ rect:CGRect, rotate:Bool = false) {
        selection = nil
        let output = rotate ? CGSize(width:rect.height,height:rect.width) : rect.size
        layers = layers.map { layer in
            var result = layer
            result.image = raster(output) { c in
                if rotate {
                    c.translateBy(x:output.width,y:0)
                    c.rotate(by:.pi/2)
                }
                c.translateBy(x:-rect.minX,y:-rect.minY)
                c.concatenate(layer.transform)
                layer.image.draw(at:.zero)
            }
            func transformMask(_ mask:Bitmap) -> Bitmap {
                Bitmap(wrappedValue:raster(output) { c in
                    if rotate { c.translateBy(x:output.width,y:0); c.rotate(by:.pi/2) }
                    c.translateBy(x:-rect.minX,y:-rect.minY)
                    c.concatenate(layer.transform)
                    mask.wrappedValue.draw(at:.zero)
                })
            }
            result.localFX = layer.localFX?.map { fx in
                var changed = fx
                changed.mask = transformMask(fx.mask)
                changed.angle = (fx.angle-layer.angle-(rotate ? 90 : 0)).truncatingRemainder(dividingBy:180)
                if let point = fx.center {
                    let old = point.applying(layer.transform)
                    let pt = CGPoint(x:old.x-rect.minX,y:old.y-rect.minY)
                    changed.center = rotate ? CGPoint(x:output.width-pt.y,y:pt.x) : pt
                }
                return changed
            }
            result.mask = layer.mask.map(transformMask)
            result.regions = layer.regions?.mapValues(transformMask)
            if let center = layer.zoomCenter {
                let old = center.applying(layer.transform)
                let translated = CGPoint(x:old.x-rect.minX,y:old.y-rect.minY)
                result.zoomCenter = rotate ? CGPoint(x:output.width-translated.y,y:translated.x) : translated
            }
            if rotate || layer.angle != 0 {
                let angle = (layer.motionAngle ?? 0)-layer.angle-(rotate ? 90 : 0)
                result.motionAngle = angle.truncatingRemainder(dividingBy:180)
            }
            result.offset = .zero
            result.angle = 0
            result.scale = 1
            return result
        }
    }
}

func raster(_ size:CGSize, _ body:(CGContext)->Void) -> UIImage {
    let f = UIGraphicsImageRendererFormat()
    f.scale = 1
    f.preferredRange = .standard
    return UIGraphicsImageRenderer(size:size,format:f).image { body($0.cgContext) }
}

enum Engine {
    static let context = CIContext(options:[.cacheIntermediates:false])
    static func render(_ p:Project, limit:CGFloat = 10000) -> UIImage? {
        let size = p.size
        let bounds = CGRect(origin:.zero,size:size)
        var composite = CIImage(color:.clear).cropped(to:bounds)
        for l in p.layers where l.visible && l.opacity > 0 {
            guard var img = CIImage(image:l.image) else { return nil }
            let center = CIVector(x:bounds.midX,y:bounds.midY)
            func process(_ e:Effect,_ v:Double,_ local:LocalFX? = nil) {
                guard v != 0 else { return }
                let point = local == nil ? l.zoomCenter : local?.center
                let focus = point.map { CIVector(x:$0.x,y:size.height-$0.y) } ?? center
                let input = img
                func apply(_ filter:String,_ args:[String:Any], clamp:Bool = false) {
                    img = (clamp ? img.clampedToExtent() : img).applyingFilter(filter,parameters:args).cropped(to:bounds)
                }
                switch e {
                case .gaussian: apply("CIGaussianBlur",["inputRadius":v],clamp:true)
                case .boxBlur: apply("CIBoxBlur",["inputRadius":v],clamp:true)
                case .unsharp: apply("CIUnsharpMask",["inputRadius":local?.radius ?? l.unsharpRadius ?? 2,"inputIntensity":v],clamp:true)
                case .noiseReduction: apply("CINoiseReduction",["inputNoiseLevel":v*0.1,"inputSharpness":0],clamp:true)
                case .motion: apply("CIMotionBlur",["inputRadius":v,"inputAngle":(local?.angle ?? l.motionAngle ?? 0)*Double.pi/180],clamp:true)
                case .zoom: apply("CIZoomBlur",["inputAmount":v,"inputCenter":focus],clamp:true)
                case .exposure: apply("CIExposureAdjust",["inputEV":v])
                case .brightness: apply("CIColorControls",["inputBrightness":v])
                case .contrast: apply("CIColorControls",["inputContrast":1+v])
                case .saturation: apply("CIColorControls",["inputSaturation":1+v])
                case .warmth: apply("CITemperatureAndTint",["inputNeutral":CIVector(x:6500+v*3000,y:0)])
                case .hue: apply("CIHueAdjust",["inputAngle":v * Double.pi/180])
                case .highlights: apply("CIHighlightShadowAdjust",["inputHighlightAmount":1-v])
                case .shadows: apply("CIHighlightShadowAdjust",["inputShadowAmount":v])
                case .sharpness: apply("CISharpenLuminance",["inputSharpness":v],clamp:true)
                case .bloom: apply("CIBloom",["inputIntensity":v,"inputRadius":25],clamp:true)
                case .vignette: apply("CIVignette",["inputIntensity":v,"inputRadius":1])
                case .sepia: apply("CISepiaTone",["inputIntensity":v])
                case .mono: apply("CIColorControls",["inputSaturation":1-v])
                case .invert: apply("CIColorPolynomial",Dictionary(uniqueKeysWithValues:["Red","Green","Blue"].map { ("input"+$0+"Coefficients",CIVector(x:v,y:1-2*v,z:0,w:0)) }))
                case .pixels: apply("CIPixellate",["inputScale":max(1,v),"inputCenter":center],clamp:true)
                case .rgb:
                    let zero = CIVector(x:0,y:0,z:0,w:0)
                    let source = img
                    func band(_ key:String,_ shift:Double) -> CIImage {
                        var params = ["inputRVector":zero,"inputGVector":zero,"inputBVector":zero,"inputAVector":zero,"inputBiasVector":CIVector(x:0,y:0,z:0,w:1)]
                        params.removeValue(forKey:key)
                        return source.clampedToExtent().transformed(by:CGAffineTransform(translationX:shift,y:0)).applyingFilter("CIColorMatrix",parameters:params)
                    }
                    let red = band("inputRVector",v)
                    let green = band("inputGVector",0)
                    let blue = band("inputBVector",-v)
                    let sum = red.applyingFilter("CIAdditionCompositing",parameters:["inputBackgroundImage":green]).applyingFilter("CIAdditionCompositing",parameters:["inputBackgroundImage":blue])
                    img = sum.applyingFilter("CISourceInCompositing",parameters:["inputBackgroundImage":source]).cropped(to:bounds)
                }
                if let bitmap = local?.mask ?? l.regions?[e.rawValue],var region = CIImage(image:bitmap.wrappedValue) {
                    if let local {
                        if local.feather > 0 {
                            region = region.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":local.feather]).cropped(to:bounds)
                        }
                        if local.opacity < 1 {
                            region = region.applyingFilter("CIColorMatrix",parameters:["inputAVector":CIVector(x:0,y:0,z:0,w:local.opacity)])
                        }
                    }
                    img = img.applyingFilter("CIBlendWithAlphaMask",parameters:["inputBackgroundImage":input,"inputMaskImage":region]).cropped(to:bounds)
                }
            }
            for e in Effect.allCases { process(e,l.effects[e.rawValue] ?? 0) }
            for item in l.localFX ?? [] where item.enabled { process(item.effect,item.value,item) }
            if let lut = l.lut {
                img = img.applyingFilter("CIColorCubeWithColorSpace",parameters:["inputCubeDimension":lut.n,"inputCubeData":lut.data,"inputColorSpace":CGColorSpace(name:CGColorSpace.sRGB)!])
            }
            if let bitmap = l.mask, let mask = CIImage(image:bitmap.wrappedValue) {
                img = img.applyingFilter("CISourceInCompositing",parameters:["inputBackgroundImage":mask])
            }
            let flip = CGAffineTransform(translationX:0,y:size.height).scaledBy(x:1,y:-1)
            img = img.transformed(by:flip.concatenating(l.transform).concatenating(flip))
            if l.opacity < 1 {
                img = img.applyingFilter("CIColorMatrix",parameters:["inputAVector":CIVector(x:0,y:0,z:0,w:l.opacity)])
            }
            composite = img.applyingFilter(Layer.modes[l.mode],parameters:["inputBackgroundImage":composite]).cropped(to:bounds)
        }
        let factor = min(1,limit/max(size.width,size.height))
        let output = composite.transformed(by:CGAffineTransform(scaleX:factor,y:factor))
        guard let cg = context.createCGImage(output,from:output.extent.integral) else { return nil }
        return UIImage(cgImage:cg)
    }
}

extension Project {
    mutating func maskStroke(_ points:[CGPoint],width:CGFloat,reveal:Bool) {
        let original = current
        current.image = original.mask?.wrappedValue ?? raster(size) { c in
            c.setFillColor(UIColor.white.cgColor)
            c.fill(CGRect(origin:.zero,size:size))
        }
        paint(points,width:width,color:.white,erase:!reveal)
        var changed = original
        changed.mask = Bitmap(wrappedValue:current.image)
        current = changed
    }
    mutating func lasso(_ points:[CGPoint]) {
        guard points.count > 2 else { return }
        let inverse = current.transform.inverted()
        current.mask = Bitmap(wrappedValue:raster(size) { c in
            c.addLines(between:points.map { $0.applying(inverse) })
            c.closePath()
            c.setFillColor(UIColor.white.cgColor)
            c.fillPath()
        })
    }
    mutating func clone(_ points:[CGPoint],source:CGPoint,width:CGFloat) {
        guard let first = points.first else { return }
        let layer = current
        let inverse = layer.transform.inverted()
        let from = source.applying(inverse), to = first.applying(inverse)
        current.image = raster(size) { c in
            layer.image.draw(at:.zero)
            // A dot needs a nonzero segment.
            c.beginPath()
            c.move(to:CGPoint(x:to.x+0.01,y:to.y))
            for p in points { c.addLine(to:p.applying(inverse)) }
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setLineWidth(width/layer.scale)
            c.replacePathWithStrokedPath()
            c.clip()
            layer.image.draw(at:CGPoint(x:to.x-from.x,y:to.y-from.y))
        }
    }
}

extension Project {
    mutating func setRegion(_ e:Effect) {
        if let selection {
            let local = current.transform.isIdentity ? selection.wrappedValue : inLayer(selection.wrappedValue)
            var regions = current.regions ?? [:]
            regions[e.rawValue] = Bitmap(wrappedValue:local)
            current.regions = regions
        } else {
            current.regions?[e.rawValue] = nil
        }
    }
    mutating func resetEffect(_ e:Effect) {
        current.effects[e.rawValue] = nil
        current.regions?[e.rawValue] = nil
        if e == .motion { current.motionAngle = nil }
        if e == .zoom { current.zoomCenter = nil }
        if e == .unsharp { current.unsharpRadius = nil }
    }
}
