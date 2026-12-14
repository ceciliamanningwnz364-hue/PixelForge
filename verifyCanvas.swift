import Foundation
import CoreGraphics
import ImageIO

let url = URL(fileURLWithPath: "Studio.png")
let src = CGImageSourceCreateWithURL(url as CFURL,nil)!
let image = CGImageSourceCreateImageAtIndex(src,0,nil)!
let w = image.width
let h = image.height
let rect = CGRect(x:w/8,y:h/2-w/3,width:3*w/4,height:w/2)
let crop = image.cropping(to:rect)!
let ctx = CGContext(data:nil,width:crop.width,height:crop.height,bitsPerComponent:8,bytesPerRow:crop.width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(crop,in:CGRect(x:0,y:0,width:crop.width,height:crop.height))
let ptr = ctx.data!.assumingMemoryBound(to:UInt8.self)
let count = crop.width*crop.height*4
let dark = (0..<count).reduce(0) { $0 + (ptr[$1] < 245 ? 1 : 0) }
print("Non-white components inside blank canvas: \(dark) / \(count)")
if dark > 0 { exit(1) }
