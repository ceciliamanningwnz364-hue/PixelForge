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
