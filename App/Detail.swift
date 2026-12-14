import UIKit
import Vision
import CoreImage

enum Foreground {
    @available(iOS 17.0, *)
    static func mask(_ image:UIImage, target:ObjectTarget) throws -> UIImage {
        let missing = CocoaError(.fileReadUnknown)
        guard let cg = image.cgImage else { throw missing }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage:cg,options:[:])
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else { throw missing }
        let ids = target.ids(in:observation.instanceMask,size:image.size,allowed:observation.allInstances)
        guard !ids.isEmpty else { throw missing }
        let buffer = try observation.generateScaledMaskForImage(forInstances:ids,from:handler)
        let alpha = CIImage(cvPixelBuffer:buffer).applyingFilter("CIMaskToAlpha")
        guard let out = Engine.context.createCGImage(alpha,from:alpha.extent) else { throw missing }
        return UIImage(cgImage:out)
    }
}

extension Project {
    mutating func detailBrush(_ tool:Tool,path:[CGPoint],width:CGFloat,strength:Double,color:UIColor,history:UIImage?) {
        guard let first = path.first else { return }
        let layer = current
        let inverse = layer.transform.inverted()
        let initial = first.applying(inverse)
        current.image = raster(size) { c in
            layer.image.draw(at:.zero)
            if tool == .smudge {
                let step = max(1,width*0.18)
                var last = first
                for target in path.dropFirst() {
                    let distance = hypot(target.x-last.x,target.y-last.y)
                    guard distance >= step || target == path.last else { continue }
                    let count = max(1,Int(ceil(distance/step)))
                    for i in 1...count {
                        let f = CGFloat(i)/CGFloat(count)
                        let center = CGPoint(x:last.x+(target.x-last.x)*f,y:last.y+(target.y-last.y)*f).applying(inverse)
                        let radius = width/layer.scale/2
                        c.saveGState()
                        c.addEllipse(in:CGRect(x:center.x-radius,y:center.y-radius,width:radius*2,height:radius*2))
                        c.clip()
                        layer.image.draw(at:CGPoint(x:center.x-initial.x,y:center.y-initial.y),blendMode:.normal,alpha:strength)
                        c.restoreGState()
                    }
                    last = target
                }
                return
            }
            c.move(to:CGPoint(x:initial.x+0.01,y:initial.y))
            for point in path { c.addLine(to:point.applying(inverse)) }
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setLineWidth(width/layer.scale)
            c.replacePathWithStrokedPath()
            c.clip()
            if tool == .historyBrush {
                history?.draw(at:.zero,blendMode:.copy,alpha:1)
            } else if tool == .replaceColor {
                c.setBlendMode(.color)
                c.setAlpha(strength)
                c.setFillColor(color.cgColor)
                c.fill(bounds)
                layer.image.draw(at:.zero,blendMode:.destinationIn,alpha:1)
            }
        }
    }
}

extension Editor {
    func selectForeground(_ target:ObjectTarget) {
        guard #available(iOS 17.0, *) else {
            studio.error = "Требуется iOS 17|Requires iOS 17|需要 iOS 17"
            return
        }
        let project = studio.project
        let mode = combine
        studio.busy = true
        DispatchQueue.global(qos:.userInitiated).async {
            let result = try? Foreground.mask(project.current.image,target:target)
            DispatchQueue.main.async {
                studio.busy = false
                if let result {
                    let mask = project.inCanvas(result)
                    studio.edit { $0.select(mask,mode:mode) }
                } else {
                    studio.error = "Объект не найден. Обведите его лассо или кистью.|No object here. Use Lasso or the selection brush.|未找到对象，请用套索或选区画笔。"
                }
            }
        }
    }
    func closePolygon() {
        if let mask = studio.project.marquee(.lasso,vertices) {
            studio.edit { $0.select(mask,mode:combine) }
        }
        vertices = []
    }
}
