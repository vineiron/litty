#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates Litty's canonical I-1 ("Sharp Classic" Gauge Arc) brand assets:
///   - `Resources/AppIcon.icns` (standard multi-resolution macOS `.icns` with PNG chunks from 16px to 1024px)
///   - `Resources/litty-mark.svg` (pure vector SVG for README & brand usage)
///
/// Usage: `swift scripts/generate-icon.swift`

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let resourcesDir = rootDir.appendingPathComponent("Resources", isDirectory: true)

extension NSBezierPath {
    var cgPath: CGPath {
        let path = CGMutablePath()
        var points = [CGPoint](repeating: .zero, count: 3)
        for i in 0..<elementCount {
            let type = element(at: i, associatedPoints: &points)
            switch type {
            case .moveTo: path.move(to: points[0])
            case .lineTo: path.addLine(to: points[0])
            case .curveTo, .cubicCurveTo: path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .quadraticCurveTo: path.addQuadCurve(to: points[1], control: points[0])
            case .closePath: path.closeSubpath()
            @unknown default: break
            }
        }
        return path
    }
}

func renderAppIconPNG(pixelSize: Int) -> Data? {
    let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        return nil
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let s = CGFloat(pixelSize)
    // Official Apple macOS HIG icon grid: 824x824 squircle centered in 1024x1024 canvas (~9.76% margin).
    let inset = s * (100.0 / 1024.0)
    let squircleRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = squircleRect.width * 0.2237
    let squirclePath = NSBezierPath(roundedRect: squircleRect, xRadius: cornerRadius, yRadius: cornerRadius).cgPath

    let obsidian = CGColor(colorSpace: cs, components: [0.045, 0.045, 0.052, 1.0])!
    let pureWhite = CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!

    // Subtle native macOS drop shadow inside the transparent canvas margin
    ctx.saveGState()
    if pixelSize >= 32 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.014),
            blur: s * 0.028,
            color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.28])!
        )
    }
    ctx.addPath(squirclePath)
    ctx.setFillColor(obsidian)
    ctx.fillPath()
    ctx.restoreGState()

    // Subtle hairline inner rim highlight for crisp Dark Mode separation
    ctx.saveGState()
    let borderW = max(1.0, s * 0.0028)
    let rimRect = squircleRect.insetBy(dx: borderW * 0.5, dy: borderW * 0.5)
    let rimPath = NSBezierPath(roundedRect: rimRect, xRadius: cornerRadius - borderW * 0.5, yRadius: cornerRadius - borderW * 0.5).cgPath
    ctx.addPath(rimPath)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.12])!)
    ctx.setLineWidth(borderW)
    ctx.strokePath()
    ctx.restoreGState()

    // Draw I-1 ("Sharp Classic" Gauge Arc) inside the squircle's optical inner box
    let markPad = squircleRect.width * 0.175
    let markRect = squircleRect.insetBy(dx: markPad, dy: markPad)

    ctx.saveGState()
    ctx.translateBy(x: markRect.minX, y: markRect.maxY)
    ctx.scaleBy(x: markRect.width, y: -markRect.height)

    let center = CGPoint(x: 0.50, y: 0.50)
    let radius: CGFloat = 0.31
    // Slight optical weight boost at tiny 16px/32px sizes so it stays legible in Finder lists
    let strokeW: CGFloat = pixelSize <= 32 ? 0.132 : 0.115
    let dotD: CGFloat = pixelSize <= 32 ? 0.172 : 0.15

    let arc = CGMutablePath()
    arc.addArc(center: center, radius: radius, startAngle: 0.14, endAngle: -.pi / 2 - 0.14, clockwise: false)
    ctx.addPath(arc)
    ctx.setStrokeColor(pureWhite)
    ctx.setLineWidth(strokeW)
    ctx.setLineCap(.butt)
    ctx.strokePath()

    let dotX = center.x + radius * cos(-.pi / 4) - dotD / 2
    let dotY = center.y + radius * sin(-.pi / 4) - dotD / 2
    ctx.setFillColor(pureWhite)
    ctx.fillEllipse(in: CGRect(x: dotX, y: dotY, width: dotD, height: dotD))
    ctx.restoreGState()

    guard let cgImg = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImg)
    return rep.representation(using: .png, properties: [:])
}

func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

// 1. Assemble Apple standard multi-resolution .icns container (PNG chunks)
let icnsEntries: [(osType: String, pixels: Int)] = [
    ("icp4", 16),    // 16x16 @1x
    ("ic11", 32),    // 16x16 @2x
    ("icp5", 32),    // 32x32 @1x
    ("ic12", 64),    // 32x32 @2x
    ("icp6", 64),    // 64x64 @1x
    ("ic07", 128),   // 128x128 @1x
    ("ic13", 256),   // 128x128 @2x
    ("ic08", 256),   // 256x256 @1x
    ("ic14", 512),   // 256x256 @2x
    ("ic09", 512),   // 512x512 @1x
    ("ic10", 1024),  // 512x512 @2x
]

var pngCache: [Int: Data] = [:]
var body = Data()

for entry in icnsEntries {
    let pngData: Data
    if let cached = pngCache[entry.pixels] {
        pngData = cached
    } else {
        guard let rendered = renderAppIconPNG(pixelSize: entry.pixels) else {
            fputs("Failed to render \(entry.pixels)px PNG\n", stderr)
            exit(1)
        }
        pngCache[entry.pixels] = rendered
        pngData = rendered
    }

    body.append(contentsOf: entry.osType.utf8)
    appendBigEndianUInt32(UInt32(8 + pngData.count), to: &body)
    body.append(pngData)
}

var icnsData = Data("icns".utf8)
appendBigEndianUInt32(UInt32(8 + body.count), to: &icnsData)
icnsData.append(body)

let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")
try icnsData.write(to: icnsURL, options: .atomic)
print("Generated \(icnsURL.path) (\(icnsData.count) bytes)")

// 2. Write canonical pure-vector SVG (`Resources/litty-mark.svg`) matching exact I-1 geometry
let r = 51.6
let cx = 128.0
let cy = 128.0
let a1 = 0.14
let a2 = -.pi / 2.0 - 0.14
let x1 = cx + r * cos(a1)
let y1 = cy + r * sin(a1)
let x2 = cx + r * cos(a2)
let y2 = cy + r * sin(a2)
let dx = cx + r * cos(-.pi / 4.0)
let dy = cy + r * sin(-.pi / 4.0)

let svg = String(
    format: """
    <svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256" fill="none">
      <rect x="0.75" y="0.75" width="254.5" height="254.5" rx="57" fill="#0B0B0D" stroke="#FFFFFF" stroke-opacity="0.12" stroke-width="1.5"/>
      <path d="M %.2f %.2f A %.2f %.2f 0 1 1 %.2f %.2f" stroke="#FFFFFF" stroke-width="19.2" stroke-linecap="butt"/>
      <circle cx="%.2f" cy="%.2f" r="12.5" fill="#FFFFFF"/>
    </svg>
    """,
    x1, y1, r, r, x2, y2, dx, dy
)

let svgURL = resourcesDir.appendingPathComponent("litty-mark.svg")
try svg.write(to: svgURL, atomically: true, encoding: .utf8)
print("Generated \(svgURL.path)")
