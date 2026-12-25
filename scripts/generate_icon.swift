import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}
let outputDir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func drawIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Rounded blue-teal gradient tile
    let pad = s * 0.08
    let rect = CGRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let card = CGPath(roundedRect: rect, cornerWidth: rect.width * 0.225, cornerHeight: rect.height * 0.225, transform: nil)
    ctx.saveGState()
    ctx.addPath(card)
    ctx.clip()
    let cols = [
        NSColor(calibratedRed: 0.16, green: 0.56, blue: 0.96, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.09, green: 0.36, blue: 0.80, alpha: 1.0).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: cols, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: s * 0.5, y: s - pad), end: CGPoint(x: s * 0.5, y: pad), options: [])
    }
    ctx.restoreGState()

    // Crisp white document silhouette
    let docW = s * 0.44
    let docH = s * 0.56
    let docX = (s - docW) * 0.5
    let docY = (s - docH) * 0.5
    let fold = docW * 0.28
    let doc = CGMutablePath()
    let r = s * 0.03
    doc.move(to: CGPoint(x: docX + r, y: docY))
    doc.addLine(to: CGPoint(x: docX + docW - r, y: docY))
    doc.addQuadCurve(to: CGPoint(x: docX + docW, y: docY + r), control: CGPoint(x: docX + docW, y: docY))
    doc.addLine(to: CGPoint(x: docX + docW, y: docY + docH - fold))
    doc.addLine(to: CGPoint(x: docX + docW - fold, y: docY + docH))
    doc.addLine(to: CGPoint(x: docX + r, y: docY + docH))
    doc.addQuadCurve(to: CGPoint(x: docX, y: docY + docH - r), control: CGPoint(x: docX, y: docY + docH))
    doc.addLine(to: CGPoint(x: docX, y: docY + r))
    doc.addQuadCurve(to: CGPoint(x: docX + r, y: docY), control: CGPoint(x: docX, y: docY))
    doc.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.035, color: NSColor.black.withAlphaComponent(0.22).cgColor)
    ctx.addPath(doc)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Fold triangle
    let fPath = CGMutablePath()
    fPath.move(to: CGPoint(x: docX + docW - fold, y: docY + docH))
    fPath.addLine(to: CGPoint(x: docX + docW - fold, y: docY + docH - fold))
    fPath.addLine(to: CGPoint(x: docX + docW, y: docY + docH - fold))
    fPath.closeSubpath()
    ctx.addPath(fPath)
    ctx.setFillColor(NSColor(calibratedWhite: 0.85, alpha: 1.0).cgColor)
    ctx.fillPath()

    // Plus badge centered in document
    let cx = s * 0.5
    let cy = docY + docH * 0.40
    let arm = docW * 0.24
    let thick = max(2, s * 0.048)
    ctx.setLineCap(.round)
    ctx.setLineWidth(thick)
    ctx.setStrokeColor(NSColor(calibratedRed: 0.12, green: 0.44, blue: 0.88, alpha: 1.0).cgColor)
    ctx.move(to: CGPoint(x: cx - arm, y: cy))
    ctx.addLine(to: CGPoint(x: cx + arm, y: cy))
    ctx.strokePath()
    ctx.move(to: CGPoint(x: cx, y: cy - arm))
    ctx.addLine(to: CGPoint(x: cx, y: cy + arm))
    ctx.strokePath()

    guard let img = ctx.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]
for (name, px) in sizes {
    if let data = drawIcon(size: px) {
        try data.write(to: outputDir.appendingPathComponent(name))
    }
}
