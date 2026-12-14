import UIKit
import CoreVideo

enum ObjectTarget {
    case all
    case tap(CGPoint)
    case box(CGRect)

    // Vision's instance map is an 8-bit label image. Zero is background.
    func ids(in buffer:CVPixelBuffer, size:CGSize, allowed:IndexSet) -> IndexSet {
        if case .all = self { return allowed }
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent8,
              CVPixelBufferLockBaseAddress(buffer,.readOnly) == kCVReturnSuccess else { return [] }
        defer { CVPixelBufferUnlockBaseAddress(buffer,.readOnly) }
        guard let raw = CVPixelBufferGetBaseAddress(buffer) else { return [] }
        let bytes = raw.assumingMemoryBound(to:UInt8.self)
        return labels(width:CVPixelBufferGetWidth(buffer),height:CVPixelBufferGetHeight(buffer),stride:CVPixelBufferGetBytesPerRow(buffer),size:size,allowed:allowed) { Int(bytes[$0]) }
    }

    func labels(width:Int,height:Int,stride:Int,size:CGSize,allowed:IndexSet,read:(Int)->Int) -> IndexSet {
        let bounds = CGRect(origin:.zero,size:size)
        let sx = CGFloat(width)/size.width, sy = CGFloat(height)/size.height
        switch self {
        case .all: return allowed
        case .tap(let p):
            guard bounds.contains(p) else { return [] }
            let x = min(width-1,Int(p.x*sx)), y = min(height-1,Int(p.y*sy))
            let id = read(y*stride+x)
            return id > 0 && allowed.contains(id) ? IndexSet(integer:id) : []
        case .box(let box):
            let rect = bounds.intersection(box.standardized)
            guard !rect.isEmpty else { return [] }
            var inside = [Int:Int](), total = [Int:Int]()
            let x0 = Int(rect.minX*sx), x1 = Int(ceil(rect.maxX*sx))
            let y0 = Int(rect.minY*sy), y1 = Int(ceil(rect.maxY*sy))
            for y in 0..<height {
                for x in 0..<width {
                    let id = read(y*stride+x)
                    if id == 0 { continue }
                    total[id,default:0] += 1
                    if x >= x0 && x < x1 && y >= y0 && y < y1 { inside[id,default:0] += 1 }
                }
            }
            let area = (x1-x0)*(y1-y0)
            var best = 0, score = 0.0
            for id in allowed {
                let hit = inside[id,default:0]
                let ratio = Double(hit)/Double(max(1,area + total[id,default:0] - hit))
                if ratio > score { score = ratio; best = id }
            }
            return best == 0 ? [] : IndexSet(integer:best)
        }
    }
}

struct LocalFX:Identifiable,Codable {
    var id = UUID()
    var mask: Bitmap
    var effect: Effect
    var value:Double
    var enabled = true
    var feather = 0.0
    var opacity = 1.0
    var angle = 0.0
    var radius = 2.0
    var center:CGPoint?
    init(_ effect:Effect,mask:UIImage) {
        self.mask = Bitmap(wrappedValue:mask)
        self.effect = effect
        switch effect {
        case .gaussian,.motion,.boxBlur,.zoom,.pixels,.rgb: value = 12
        case .mono,.invert,.sepia,.unsharp: value = 1
        case .hue: value = 45
        case .brightness: value = 0.15
        default: value = 0.5
        }
    }
}

extension Project {
    mutating func put(_ edit:LocalFX) {
        var stack = current.localFX ?? []
        if let i = stack.firstIndex(where:{$0.id == edit.id}) { stack[i] = edit }
        else { stack.append(edit) }
        current.localFX = stack
    }
    func selectedFilter(_ effect:Effect) -> LocalFX? {
        guard let mask = selection?.wrappedValue else { return nil }
        return LocalFX(effect,mask:current.transform.isIdentity ? mask : inLayer(mask))
    }
    mutating func refine(_ points:[CGPoint],width:CGFloat,subtract:Bool) {
        guard let first = points.first else { return }
        let stamp = raster(size) { c in
            c.setStrokeColor(UIColor.white.cgColor)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setLineWidth(width)
            c.move(to:CGPoint(x:first.x+0.01,y:first.y))
            points.forEach { c.addLine(to:$0) }
            c.strokePath()
        }
        select(stamp,mode:subtract ? .subtract : .add)
    }
}
