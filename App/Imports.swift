import UIKit
import CoreText

struct Cube: Codable {
    let n: Int
    let data: Data
    let name: String
    init(_ text:String, name:String) throws {
        let invalid = CocoaError(.fileReadCorruptFile)
        var size = 0
        var values = [Float]()
        for line in text.split(whereSeparator:{ $0.isNewline }) {
            let fields = line.prefix(while:{$0 != "#"}).split(whereSeparator:{ $0.isWhitespace })
            guard let head = fields.first else { continue }
            switch head {
            case "TITLE": continue
            case "LUT_3D_SIZE":
                guard size == 0,fields.count == 2,let s = Int(fields[1]),(2...65).contains(s) else { throw invalid }
                size = s
            case "DOMAIN_MIN","DOMAIN_MAX":
                guard fields.count == 4,fields.dropFirst().allSatisfy({ Float($0) == (head == "DOMAIN_MIN" ? 0 : 1) }) else { throw invalid }
            default:
                guard size > 0,fields.count == 3,values.count < size*size*size*4 else { throw invalid }
                for field in fields {
                    guard let v = Float(field),v.isFinite,abs(v) <= 16 else { throw invalid }
                    values.append(v)
                }
                values.append(1)
            }
        }
        guard size > 0, values.count == 4*size*size*size else { throw invalid }
        n = size
        data = values.withUnsafeBytes { Data($0) }
        self.name = name
    }
}

struct Preset: Codable {
    var effects: [Int:Double]
    var motionAngle:Double?
    var unsharpRadius:Double?
    func checked() throws -> [Int:Double] {
        guard (-180.0...180.0).contains(motionAngle ?? 0), (0.1...100.0).contains(unsharpRadius ?? 2) else { throw CocoaError(.fileReadCorruptFile) }
        for (i,v) in effects {
            guard let effect = Effect(rawValue:i),effect.range.contains(v) else { throw CocoaError(.fileReadCorruptFile) }
        }
        return effects
    }
}

enum Fonts {
    static var folder: URL { Studio.path.deletingLastPathComponent().appendingPathComponent("Fonts",isDirectory:true) }
    static func register(_ data:Data,save:Bool) throws -> String {
        guard let provider = CGDataProvider(data:data as CFData),let font = CGFont(provider),let name = font.postScriptName as String? else { throw CocoaError(.fileReadCorruptFile) }
        if UIFont(name:name,size:20) == nil {
            guard CTFontManagerRegisterGraphicsFont(font,nil) else { throw CocoaError(.fileReadCorruptFile) }
        }
        if save {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let file = Data(name.utf8).map { String(format:"%02x",$0) }.joined()
            try data.write(to:folder.appendingPathComponent(file),options:.atomic)
        }
        return name
    }
    static func restore() -> [String] {
        let urls = (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
        return urls.compactMap { try? register(Data(contentsOf:$0),save:false) }
    }
}
