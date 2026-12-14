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
