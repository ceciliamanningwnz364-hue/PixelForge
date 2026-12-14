import XCTest
@testable import PixelForge

final class Tests:XCTestCase {
    let size = CGSize(width:64,height:64)
    func testEveryFilterAndMode() throws {
        var p = Project.blank(size)
        p.insert(p.current.image)
        for e in Effect.allCases {
            p.current.effects = [e.rawValue:e.range.upperBound/2]
            XCTAssertEqual(Engine.render(p)?.size,size)
        }
        for i in Layer.modes.indices {
            p.current.mode = i
            XCTAssertNotNil(Engine.render(p)?.pngData())
        }
    }
    func testBrushMaskAndRestore() throws {
        var p = Project.blank(size)
        let point = CGPoint(x:32,y:32)
        p.paint([point],width:12,color:.black,erase:false)
        let drawn = try XCTUnwrap(Engine.render(p)?.pngData())
        p.maskStroke([point],width:12,reveal:false)
        XCTAssertNotEqual(Engine.render(p)?.pngData(),drawn)
        p.maskStroke([point],width:12,reveal:true)
        p.lasso([.zero,CGPoint(x:60,y:0),point])
        p.reframe(CGRect(x:0,y:0,width:40,height:30),rotate:true)
        let saved = try PropertyListEncoder().encode(p)
        let restored = try PropertyListDecoder().decode(Project.self,from:saved)
        XCTAssertEqual(restored.size,CGSize(width:30,height:40))
        XCTAssertNotNil(restored.current.mask)
        XCTAssertEqual(Engine.render(restored)?.pngData(),Engine.render(p)?.pngData())
    }
    func testImports() throws {
        XCTAssertThrowsError(try Cube("LUT_3D_SIZE 3",name:"bad"))
        XCTAssertThrowsError(try Preset(effects:[0:9999]).checked())
        let lut = try Cube("LUT_3D_SIZE 2\n"+String(repeating:"0 0 0\n",count:8),name:"Black")
        var p = Project.blank(size)
        let original = Engine.render(p)?.pngData()
        p.current.lut = lut
        let output = try XCTUnwrap(Engine.render(p)?.pngData())
        XCTAssertNotEqual(original,output)
    }
}

extension Tests {
    func pixel(_ p:Project,_ x:Int = 32,_ y:Int = 32) throws -> [UInt8] {
        let cg = try XCTUnwrap(Engine.render(p)?.cgImage?.cropping(to:CGRect(x:x,y:y,width:1,height:1)))
        var bytes = [UInt8](repeating:0,count:4)
        try bytes.withUnsafeMutableBytes { raw in
            let c = try XCTUnwrap(CGContext(data:raw.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
            c.draw(cg,in:CGRect(x:0,y:0,width:1,height:1))
        }
        return bytes
    }
    func testGaussianAndMaskPixels() throws {
        var p = Project.blank(size)
        let pt = CGPoint(x:32,y:32)
        p.paint([pt],width:6,color:.black,erase:false)
        XCTAssertLessThan(try pixel(p)[0],5)
        p.current.effects[Effect.gaussian.rawValue] = 5
        let luminance = try pixel(p)[0]
        XCTAssertTrue((1...254).contains(luminance))
        XCTAssertEqual(Double(try pixel(p,35,32)[0]),Double(try pixel(p,32,35)[0]),accuracy:3)
        p.maskStroke([pt],width:10,reveal:false)
        XCTAssertEqual(try pixel(p)[3],0)
        p.maskStroke([pt],width:10,reveal:true)
        XCTAssertEqual(try pixel(p)[3],255)
    }
    func testCloneAndEraser() throws {
        var p = Project.blank(size)
        let pt = CGPoint(x:32,y:32)
        p.paint([pt],width:12,color:.red,erase:false)
        p.clone([CGPoint(x:18,y:32)],source:pt,width:8)
        XCTAssertLessThan(try pixel(p,18,32)[1],5)
        p.paint([pt],width:8,color:.black,erase:true)
        XCTAssertEqual(try pixel(p)[3],0)
    }
}

extension Tests {
    func testConnectedColorAndTolerance() throws {
        var p = Project.blank(size)
        p.drawShape(.rectangle,CGPoint(x:25,y:0),CGPoint(x:38,y:64),color:.black,secondary:.white,width:1,filled:true,sides:4)
        let pixels = try XCTUnwrap(Pixels(p.current.image))
        let seed = CGPoint(x:5,y:5)
        let left = try XCTUnwrap(pixels.region(at:seed,tolerance:0,connected:true))
        p.cutout(left,color:.red)
        XCTAssertLessThan(try pixel(p,5,5)[1],5)
        XCTAssertGreaterThan(try pixel(p,55,5)[1],250)
        let both = try XCTUnwrap(pixels.region(at:seed,tolerance:0,connected:false))
        p.cutout(both,color:nil)
        XCTAssertEqual(try pixel(p,55,5)[3],0)
        XCTAssertEqual(try pixel(p,32,5)[3],255)
        let all = try XCTUnwrap(pixels.region(at:seed,tolerance:255,connected:true))
        p.cutout(all,color:nil)
        XCTAssertEqual(try pixel(p)[3],0)
    }
    func testSelectionsLimitPainting() throws {
        var p = Project.blank(size)
        let box = try XCTUnwrap(p.marquee(.box,[CGPoint.zero,CGPoint(x:48,y:20)]))
        let oval = try XCTUnwrap(p.marquee(.oval,[CGPoint.zero,CGPoint(x:20,y:20)]))
        p.select(box,mode:.replace)
        p.select(oval,mode:.subtract)
        let before = p.current.image
        p.paint([CGPoint(x:1,y:10),CGPoint(x:62,y:10)],width:10,color:.black,erase:false)
        p.constrain(before)
        XCTAssertGreaterThan(try pixel(p,10,10)[0],250)
        XCTAssertLessThan(try pixel(p,30,10)[0],5)
        XCTAssertGreaterThan(try pixel(p,54,10)[0],250)
        p.invertSelection()
        p.select(oval,mode:.intersect)
        p.select(box,mode:.add)
        let data = try PropertyListEncoder().encode(p)
        XCTAssertNotNil(try PropertyListDecoder().decode(Project.self,from:data).selection)
    }
    func testGradientAndTools() throws {
        XCTAssertEqual(Set(Tool.groups.flatMap { $0 }),Set(Tool.allCases))
        var p = Project.blank(size)
        p.drawShape(.gradient,CGPoint(x:0,y:0),CGPoint(x:64,y:0),color:.black,secondary:.white,width:1,filled:true,sides:4)
        let first = try pixel(p)[0]
        XCTAssertLessThan(try pixel(p,3,3)[0],try pixel(p,60,3)[0])
        p.retouch(.burn,path:[CGPoint(x:32,y:32)],width:15,strength:1,boost:false)
        XCTAssertLessThan(try pixel(p)[0],first)
        p.retouch(.dodge,path:[CGPoint(x:32,y:32)],width:15,strength:1,boost:false)
        XCTAssertEqual(Double(try pixel(p)[0]),Double(first),accuracy:5)
    }
}

extension Tests {
    func testSnapshotAndSampler() throws {
        var p = Project.blank(size)
        let before = p.current.image
        let point = CGPoint(x:10,y:15)
        p.paint([point],width:6,color:.blue,erase:false)
        let pixels = try XCTUnwrap(Pixels(p.current.image))
        var red:CGFloat = 0,green:CGFloat = 0,blue:CGFloat = 0,alpha:CGFloat = 0
        try XCTUnwrap(pixels.sample(point)).getRed(&red,green:&green,blue:&blue,alpha:&alpha)
        XCTAssertLessThan(red,0.1)
        XCTAssertGreaterThan(blue,0.9)
        p.detailBrush(.historyBrush,path:[point],width:10,strength:1,color:.black,history:before)
        XCTAssertGreaterThan(try pixel(p,10,15)[0],250)
        XCTAssertNil(pixels.sample(CGPoint(x:-1,y:45)))
    }
}

extension Tests {
    func testGaussianZeroAndRegionalEdge() throws {
        var p = Project.blank(size)
        p.drawShape(.rectangle,.zero,CGPoint(x:32,y:64),color:.black,secondary:.white,width:1,filled:true,sides:4)
        let before = try XCTUnwrap(Engine.render(p)?.pngData())
        p.current.effects[Effect.gaussian.rawValue] = 0
        XCTAssertEqual(before,Engine.render(p)?.pngData())
        let right = try XCTUnwrap(p.marquee(.box,[CGPoint(x:32,y:0),CGPoint(x:64,y:64)]))
        p.select(right,mode:.replace)
        p.setRegion(.gaussian)
        p.selection = nil
        p.current.effects[Effect.gaussian.rawValue] = 7
        XCTAssertLessThan(try pixel(p,31,32)[0],3)
        XCTAssertLessThan(try pixel(p,32,32)[0],253)
        XCTAssertGreaterThan(try pixel(p,63,32)[0],250)
        XCTAssertEqual(try pixel(p,63,32)[3],255)
        let loaded = try PropertyListDecoder().decode(Project.self,from:PropertyListEncoder().encode(p))
        XCTAssertEqual(try pixel(loaded,32,32),try pixel(p,32,32))
        p.resetEffect(.gaussian)
        XCTAssertEqual(before,Engine.render(p)?.pngData())
    }
    func testMotionAngle() throws {
        var p = Project.blank(size)
        p.paint([CGPoint(x:32,y:32)],width:6,color:.black,erase:false)
        p.current.effects[Effect.motion.rawValue] = 12
        XCTAssertLessThan(try pixel(p,39,32)[0],try pixel(p,32,39)[0])
        p.current.motionAngle = 90
        XCTAssertGreaterThan(try pixel(p,39,32)[0],try pixel(p,32,39)[0])
    }
}

extension Tests {
    func testOneInstanceFromTapOrBox() {
        let map = [1,1,0,2,2,99, 1,1,0,2,2,99, 0,0,0,0,0,99, 3,3,3,0,0,99]
        func hits(_ target:ObjectTarget) -> IndexSet {
            target.labels(width:5,height:4,stride:6,size:CGSize(width:500,height:400),allowed:[1,2,3]) { map[$0] }
        }
        XCTAssertEqual(hits(.tap(CGPoint(x:450,y:70))),[2])
        XCTAssertEqual(hits(.tap(CGPoint(x:12,y:350))),[3])
        XCTAssertTrue(hits(.tap(CGPoint(x:250,y:100))).isEmpty)
        XCTAssertTrue(hits(.tap(CGPoint(x:-10,y:15))).isEmpty)
        XCTAssertEqual(hits(.box(CGRect(x:0,y:0,width:310,height:200))),[1])
        XCTAssertEqual(hits(.all),[1,2,3])
    }

    func testSeparateBlurAndSecondEffect() throws {
        var p = Project.blank(size)
        for x in [16,48] {
            p.paint([CGPoint(x:x,y:32)],width:8,color:.black,erase:false)
        }
        p.refine([CGPoint(x:16,y:32)],width:20,subtract:false)
        var left = try XCTUnwrap(p.selectedFilter(.gaussian))
        left.value = 6
        p.put(left)
        p.selection = nil
        let luminance = try pixel(p,16,32)[0]
        XCTAssertTrue((1...254).contains(luminance))
        XCTAssertEqual(try pixel(p,48,32)[0],0)
        p.refine([CGPoint(x:48,y:32)],width:18,subtract:false)
        let right = try XCTUnwrap(p.selectedFilter(.invert))
        p.put(right)
        p.selection = nil
        XCTAssertEqual(try pixel(p,48,32)[0],255)
        XCTAssertEqual(try pixel(p,16,32)[0],luminance)
        left.enabled = false
        p.put(left)
        XCTAssertEqual(try pixel(p,16,32)[0],0)
        XCTAssertEqual(p.current.localFX?.count,2)
        let restored = try PropertyListDecoder().decode(Project.self,from:PropertyListEncoder().encode(p))
        XCTAssertEqual(try pixel(restored,48,32)[0],255)
        XCTAssertEqual(try pixel(restored,16,32)[0],0)
    }

    func testTransformAndBrushSubtraction() throws {
        var p = Project.blank(size)
        p.current.offset = CGSize(width:10,height:0)
        p.refine([CGPoint(x:35,y:32)],width:25,subtract:false)
        p.refine([CGPoint(x:35,y:32)],width:5,subtract:true)
        p.put(try XCTUnwrap(p.selectedFilter(.invert)))
        p.selection = nil
        XCTAssertEqual(try pixel(p,35,32)[0],255)
        XCTAssertEqual(try pixel(p,43,32)[0],0)
        XCTAssertEqual(try pixel(p,52,32)[0],255)
        p.reframe(CGRect(x:20,y:10,width:40,height:40))
        XCTAssertEqual(try pixel(p,23,22)[0],0)
        XCTAssertEqual(try pixel(p,15,22)[0],255)
    }
}

extension Tests {
    func testFullSizeBlankPreviewAndPNG() throws {
        let p = Project.blank(CGSize(width:1440,height:1440))
        let preview = try XCTUnwrap(Engine.render(p,limit:1600))
        let export = try XCTUnwrap(Engine.render(p)?.pngData())
        let restored = try XCTUnwrap(UIImage(data:export))
        for image in [preview,restored] {
            let buffer = try XCTUnwrap(Pixels(image))
            XCTAssertEqual(buffer.rgba.count,1440*1440*4)
            XCTAssertTrue(buffer.rgba.allSatisfy { $0 == 255 })
        }
    }
}
