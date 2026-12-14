import UIKit

enum CombineMode: Int, CaseIterable {
    case replace, add, subtract, intersect
    var name:String { ["Новое|New|新建","Добавить|Add|添加","Вычесть|Subtract|减去","Пересечь|Intersect|交集"][rawValue] }
}
struct Pixels {
    let w:Int
    let h:Int
    var rgba:[UInt8]

    init?(_ image:UIImage) {
        guard let cg = image.cgImage else { return nil }
        w = cg.width
        h = cg.height
        let width = w, height = h
        var raw = [UInt8](repeating:0,count:w*h*4)
        let success = raw.withUnsafeMutableBytes { buffer -> Bool in
            guard let c = CGContext(data:buffer.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            c.draw(cg,in:CGRect(x:0,y:0,width:width,height:height))
            return true
        }
        guard success else { return nil }
        rgba = raw
    }
    func index(_ p:CGPoint) -> Int? {
        guard p.x >= 0, p.y >= 0, p.x < CGFloat(w), p.y < CGFloat(h) else { return nil }
        return Int(p.y)*w+Int(p.x)
    }
    func sample(_ p:CGPoint) -> UIColor? {
        guard let i = index(p) else { return nil }
        let alpha = CGFloat(rgba[i*4+3])
        guard alpha > 0 else { return .clear }
        return UIColor(red:CGFloat(rgba[i*4])/alpha,green:CGFloat(rgba[i*4+1])/alpha,blue:CGFloat(rgba[i*4+2])/alpha,alpha:alpha/255)
    }
    func region(at p:CGPoint,tolerance:Int,connected:Bool) -> UIImage? {
        guard let start = index(p) else { return nil }
        let r = Int(rgba[4*start]), g = Int(rgba[4*start+1]), b = Int(rgba[4*start+2]), a = Int(rgba[4*start+3])
        func matches(_ i:Int) -> Bool {
            abs(Int(rgba[4*i])-r) <= tolerance &&
            abs(Int(rgba[4*i+1])-g) <= tolerance &&
            abs(Int(rgba[4*i+2])-b) <= tolerance &&
            abs(Int(rgba[4*i+3])-a) <= tolerance
        }
        var alpha = [UInt8](repeating:0,count:w*h)
        if connected {
            var stack = [Int32(start)]
            alpha[start] = 255
            func visit(_ i:Int) {
                if alpha[i] == 0 && matches(i) {
                    alpha[i] = 255
                    stack.append(Int32(i))
                }
            }
            while let next = stack.popLast() {
                let i = Int(next)
                if i%w > 0 { visit(i-1) }
                if i%w < w-1 { visit(i+1) }
                if i >= w { visit(i-w) }
                if i < w*(h-1) { visit(i+w) }
            }
        } else {
            for i in alpha.indices where matches(i) { alpha[i] = 255 }
        }
        guard let provider = CGDataProvider(data:Data(alpha) as CFData),
              let cg = CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:8,bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGBitmapInfo(rawValue:0),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent) else { return nil }
        let rect = CGRect(x:0,y:0,width:w,height:h)
        return raster(rect.size) { c in
            c.translateBy(x:0,y:rect.height)
            c.scaleBy(x:1,y:-1)
            c.clip(to:rect,mask:cg)
            c.setFillColor(UIColor.white.cgColor)
            c.fill(rect)
        }
    }
}

extension Project {
    var bounds:CGRect { CGRect(origin:.zero,size:size) }
    func inLayer(_ image:UIImage) -> UIImage {
        raster(size) { c in
            c.concatenate(current.transform.inverted())
            image.draw(at:.zero)
        }
    }
    func inCanvas(_ image:UIImage) -> UIImage {
        raster(size) { c in
            c.concatenate(current.transform)
            image.draw(at:.zero)
        }
    }
    mutating func select(_ mask:UIImage, mode:CombineMode) {
        let old = selection?.wrappedValue
        let result = raster(size) { _ in
            guard let old,mode != .replace else { mask.draw(at:.zero); return }
            old.draw(at:.zero)
            let blend:CGBlendMode = mode == .subtract ? .destinationOut : (mode == .intersect ? .destinationIn : .normal)
            mask.draw(at:.zero,blendMode:blend,alpha:1)
        }
        selection = Bitmap(wrappedValue:result)
    }
    mutating func invertSelection() {
        let old = selection?.wrappedValue
        selection = Bitmap(wrappedValue:raster(size) { c in
            c.setFillColor(UIColor.white.cgColor)
            c.fill(bounds)
            old?.draw(at:.zero,blendMode:.destinationOut,alpha:1)
        })
    }
    mutating func constrain(_ before:UIImage) {
        guard let selection else { return }
        let mask = inLayer(selection.wrappedValue)
        let after = current.image
        current.image = raster(size) { c in
            before.draw(at:.zero)
            mask.draw(at:.zero,blendMode:.destinationOut,alpha:1)
            c.setBlendMode(.plusLighter)
            c.beginTransparencyLayer(auxiliaryInfo:nil)
            after.draw(at:.zero)
            mask.draw(at:.zero,blendMode:.destinationIn,alpha:1)
            c.endTransparencyLayer()
        }
    }
    mutating func cutout(_ mask:UIImage, color:UIColor?) {
        let before = current.image
        current.image = raster(size) { c in
            before.draw(at:.zero)
            if let color {
                c.beginTransparencyLayer(auxiliaryInfo:nil)
                c.setFillColor(color.cgColor)
                c.fill(bounds)
                mask.draw(at:.zero,blendMode:.destinationIn,alpha:1)
                c.endTransparencyLayer()
            } else {
                mask.draw(at:.zero,blendMode:.destinationOut,alpha:1)
            }
        }
    }
    func marquee(_ tool:Tool, _ path:[CGPoint]) -> UIImage? {
        guard let a = path.first, let b = path.last else { return nil }
        var rect = CGRect(x:a.x,y:a.y,width:b.x-a.x,height:b.y-a.y).standardized
        if tool == .row { rect = CGRect(x:0,y:floor(a.y),width:size.width,height:1) }
        if tool == .column { rect = CGRect(x:floor(a.x),y:0,width:1,height:size.height) }
        if tool == .lasso {
            guard path.count > 2 else { return nil }
        } else if rect.isEmpty || !rect.intersects(bounds) { return nil }
        return raster(size) { c in
            c.setFillColor(UIColor.white.cgColor)
            if tool == .lasso {
                c.addLines(between:path)
                c.closePath()
                c.fillPath()
            } else if tool == .oval { c.fillEllipse(in:rect) }
            else { c.fill(rect) }
        }
    }
}
