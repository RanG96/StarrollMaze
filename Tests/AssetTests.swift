import Foundation
import CoreGraphics
import ImageIO

@main struct AssetTests {
    static func main() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let assets = root.appendingPathComponent("BalanceMaze/Assets.xcassets")
        func decode(_ url: URL) -> CGImage {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                fatalError("Missing or invalid image: \(url.path)")
            }
            return image
        }
        func pixels(_ image: CGImage) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: 32*32*4)
            bytes.withUnsafeMutableBytes { buffer in
                let context = CGContext(data: buffer.baseAddress, width: 32, height: 32,
                    bitsPerComponent: 8, bytesPerRow: 128, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(image, in: CGRect(x: 0, y: 0, width: 32, height: 32))
            }
            return bytes
        }
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: root.appendingPathComponent("BalanceMaze/Info.plist")), format: nil) as! [String: Any]
        let chineseNames = root.appendingPathComponent("BalanceMaze/zh_CN.lproj/InfoPlist.strings")
        let names = FileManager.default.fileExists(atPath: chineseNames.path)
            ? try PropertyListSerialization.propertyList(from: Data(contentsOf: chineseNames), format: nil) as! [String: Any] : plist
        precondition(names["CFBundleDisplayName"] as? String == "Starroll Maze")
        let iconSet = assets.appendingPathComponent("AppIcon.appiconset")
        let contents = try JSONSerialization.jsonObject(with: Data(contentsOf: iconSet.appendingPathComponent("Contents.json"))) as! [String: Any]
        let iconEntries = contents["images"] as! [[String: Any]]
        let icon = decode(iconSet.appendingPathComponent(iconEntries[0]["filename"] as! String))
        precondition(icon.width == 1024 && icon.height == 1024, "iOS icon must be 1024 square")
        precondition([CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(icon.alphaInfo), "App icon must be opaque")
        let iconPixels = pixels(icon)
        let brightness = stride(from: 0, to: iconPixels.count, by: 4).map {
            (Int(iconPixels[$0])+Int(iconPixels[$0+1])+Int(iconPixels[$0+2]))/3
        }
        precondition(brightness.reduce(0, +) > brightness.count*40, "App icon must not be a black placeholder")
        precondition(brightness.max()! - brightness.min()! > 40, "App icon needs visible artwork")
        var uniqueLevelImages = Set<Data>()
        for name in Set(MazeLevel.all.map(\.artAsset)) {
            let url = assets.appendingPathComponent("\(name).imageset/\(name).png")
            let image = decode(url)
            precondition(image.width >= 512 && image.height >= 512)
            uniqueLevelImages.insert(try Data(contentsOf: url))
        }
        precondition(uniqueLevelImages.count == 12, "Fixed levels must not share identical image files")
        var uniqueMarbles = Set<Data>()
        for theme in MazeTheme.allCases {
            let name = theme.ballAsset
            let url = assets.appendingPathComponent("\(name).imageset/\(name).png")
            let image = decode(url), data = pixels(image)
            precondition(image.width == image.height)
            precondition(data[3] < 10 && data[(31*32+31)*4+3] < 10, "Marble corners must be transparent")
            precondition(data[(16*32+16)*4+3] > 200, "Marble center must be visible")
            uniqueMarbles.insert(try Data(contentsOf: url))
        }
        precondition(uniqueMarbles.count == 6)
        print("PASS: app name, nonblack opaque 1024 icon, 12 unique level illustrations, six distinct transparent marble sprites")
    }
}
