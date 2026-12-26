#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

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
    let inset = s * (100.0 / 1024.0)
    let squircleRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = squircleRect.width * 0.2237
    let squirclePath = NSBezierPath(roundedRect: squircleRect, xRadius: cornerRadius, yRadius: cornerRadius).cgPath

    let obsidian = CGColor(colorSpace: cs, components: [0.045, 0.045, 0.052, 1.0])!
    let pureWhite = CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!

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

    ctx.saveGState()
    let borderW = max(1.0, s * 0.0028)
    let rimRect = squircleRect.insetBy(dx: borderW * 0.5, dy: borderW * 0.5)
    let rimPath = NSBezierPath(roundedRect: rimRect, xRadius: cornerRadius - borderW * 0.5, yRadius: cornerRadius - borderW * 0.5).cgPath
    ctx.addPath(rimPath)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.12])!)
    ctx.setLineWidth(borderW)
    ctx.strokePath()
    ctx.restoreGState()

    let markPad = squircleRect.width * 0.2553
    let markRect = squircleRect.insetBy(dx: markPad, dy: markPad)
    let side = markRect.width
    let arm = side * 0.3604
    let gap = side * 0.1667
    let corner = side * 0.0952
    let tile = side - arm - gap

    ctx.saveGState()
    ctx.translateBy(x: markRect.minX, y: markRect.maxY)
    ctx.scaleBy(x: 1, y: -1)

    let mark = CGMutablePath()
    mark.move(to: CGPoint(x: 0, y: corner))
    mark.addArc(tangent1End: .zero, tangent2End: CGPoint(x: arm, y: 0), radius: corner)
    mark.addArc(tangent1End: CGPoint(x: arm, y: 0), tangent2End: CGPoint(x: arm, y: side - arm), radius: corner)
    mark.addArc(tangent1End: CGPoint(x: arm, y: side - arm), tangent2End: CGPoint(x: side, y: side - arm), radius: corner + gap)
    mark.addArc(tangent1End: CGPoint(x: side, y: side - arm), tangent2End: CGPoint(x: side, y: side), radius: corner)
    mark.addArc(tangent1End: CGPoint(x: side, y: side), tangent2End: CGPoint(x: 0, y: side), radius: corner)
    mark.addArc(tangent1End: CGPoint(x: 0, y: side), tangent2End: .zero, radius: corner)
    mark.closeSubpath()
    mark.addRoundedRect(
        in: CGRect(x: side - tile, y: 0, width: tile, height: tile),
        cornerWidth: corner,
        cornerHeight: corner
    )
    ctx.addPath(mark)
    ctx.setFillColor(pureWhite)
    ctx.fillPath()
    ctx.restoreGState()

    guard let cgImg = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImg)
    return rep.representation(using: .png, properties: [:])
}

func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

let icnsEntries: [(osType: String, pixels: Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("icp6", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024),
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

let svg = """
<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256" fill="none">
  <rect x="0.75" y="0.75" width="254.5" height="254.5" rx="57" fill="#0B0B0D" stroke="#FFFFFF" stroke-opacity="0.12" stroke-width="1.5"/>
  <path d="M 77.40 65.50 H 98.65 A 11.90 11.90 0 0 1 110.55 77.40 V 112.71 A 32.74 32.74 0 0 0 143.29 145.45 H 178.60 A 11.90 11.90 0 0 1 190.50 157.35 V 178.60 A 11.90 11.90 0 0 1 178.60 190.50 H 77.40 A 11.90 11.90 0 0 1 65.50 178.60 V 77.40 A 11.90 11.90 0 0 1 77.40 65.50 Z" fill="#FFFFFF"/>
  <rect x="131.39" y="65.50" width="59.11" height="59.11" rx="11.90" fill="#FFFFFF"/>
</svg>
"""

let svgURL = resourcesDir.appendingPathComponent("litty-mark.svg")
try svg.write(to: svgURL, atomically: true, encoding: .utf8)
print("Generated \(svgURL.path)")
