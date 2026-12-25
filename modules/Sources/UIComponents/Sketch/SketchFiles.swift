//
//  SketchFiles.swift
//
//  The tiles and pictures of the drawn themes. They are loose WebP files, because
//  an asset catalog can't hold WebP and the same pictures as PNG are far larger.
//

import Models
import SwiftUI
import UIKit

enum SketchFile {
    /// All pictures are drawn for screens with three pixels to a point.
    private static let scale: CGFloat = 3
    private static let loaded = NSCache<NSString, UIImage>()

    static func image(_ name: String, look: NighthawkSetting.DrawnLook) -> UIImage? {
        let file = "sketch-\(look.rawValue)-\(name)"
        if let image = loaded.object(forKey: file as NSString) { return image }
        guard let url = Bundle.module.url(forResource: file, withExtension: "webp"),
              let data = try? Data(contentsOf: url),
              let image = UIImage(data: data, scale: scale)
        else {
            assertionFailure("Unable to load the picture \(file).")
            return nil
        }
        loaded.setObject(image, forKey: file as NSString)
        return image
    }
}

/// Tiles in one color each. A tile holds only the shape of the grain, and `ImagePaint`
/// can't tint, so each color that is on screen gets a tile of its own.
enum SketchTile {
    private static let tinted = NSCache<NSString, UIImage>()

    static func image(_ texture: Sketch.Texture, look: NighthawkSetting.DrawnLook, ink: SketchInk) -> Image? {
        let color = UIColor(red: ink.red, green: ink.green, blue: ink.blue, alpha: 1)
        let name = [ink.red, ink.green, ink.blue].map { String(Int(($0 * 255).rounded())) }.joined(separator: ".")
        let key = "\(look.rawValue)-\(texture.rawValue)-\(name)" as NSString
        if let tile = tinted.object(forKey: key) { return Image(uiImage: tile) }
        guard let grain = SketchFile.image(texture.rawValue, look: look) else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = grain.scale
        format.preferredRange = .standard
        let area = CGRect(origin: .zero, size: grain.size)
        let tile = UIGraphicsImageRenderer(size: grain.size, format: format).image { context in
            color.setFill()
            context.fill(area)
            grain.draw(in: area, blendMode: .destinationIn, alpha: 1)
        }
        tinted.setObject(tile, forKey: key)
        return Image(uiImage: tile)
    }
}
