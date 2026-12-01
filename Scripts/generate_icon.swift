#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconsetURL = outDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconsetURL)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS standard icon inset (~9.7% margin around squircle)
    let inset = s * 0.097
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = rect.width * 0.225

    // Drop shadow behind rounded square
    ctx.saveGState()
    let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.035, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
    ctx.addPath(bgPath)
    ctx.setFillColor(CGColor(red: 0.10, green: 0.45, blue: 0.91, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient fill clipped to rounded square
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let gradientColors = [
        CGColor(red: 0.26, green: 0.56, blue: 0.98, alpha: 1.0), // Top bright Google Blue
        CGColor(red: 0.10, green: 0.38, blue: 0.85, alpha: 1.0), // Bottom deep blue
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: gradientColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: rect.midX, y: rect.maxY),
        end: CGPoint(x: rect.midX, y: rect.minY),
        options: []
    )

    // Subtle top specular highlight
    let highlightRect = CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height * 0.55)
    let highlightGrad = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.22),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        highlightGrad,
        start: CGPoint(x: highlightRect.midX, y: rect.maxY),
        end: CGPoint(x: highlightRect.midX, y: rect.midY),
        options: []
    )

    // Outer subtle white circle ring
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let circleRadius = rect.width * 0.305
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.30))
    ctx.setLineWidth(rect.width * 0.055)
    ctx.addArc(center: center, radius: circleRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // Crisp white checkmark
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.025, color: CGColor(red: 0, green: 0.12, blue: 0.35, alpha: 0.32))
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1.0))
    ctx.setLineWidth(rect.width * 0.095)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let checkPath = CGMutablePath()
    checkPath.move(to: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.minY + rect.height * 0.49))
    checkPath.addLine(to: CGPoint(x: rect.minX + rect.width * 0.45, y: rect.minY + rect.height * 0.33))
    checkPath.addLine(to: CGPoint(x: rect.minX + rect.width * 0.75, y: rect.minY + rect.height * 0.67))
    ctx.addPath(checkPath)
    ctx.strokePath()
    ctx.restoreGState()

    // Small yellow/gold accent dot (Google accent)
    let dotRadius = rect.width * 0.055
    let dotCenter = CGPoint(x: rect.minX + rect.width * 0.77, y: rect.minY + rect.height * 0.25)
    ctx.setFillColor(CGColor(red: 0.99, green: 0.76, blue: 0.18, alpha: 1.0))
    ctx.addArc(center: dotCenter, radius: dotRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.fillPath()

    ctx.restoreGState()

    let cgImage = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (filename, px) in sizes {
    let data = renderIcon(size: px)
    try data.write(to: iconsetURL.appendingPathComponent(filename))
}
print("Generated iconset at \(iconsetURL.path)")
