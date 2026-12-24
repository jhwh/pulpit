#!/usr/bin/env swift
// Recreate the Pulpit home screen artwork with Core Graphics on macOS.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                    space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.translateBy(x: 0, y: 1024)
ctx.scaleBy(x: 1, y: -1)

func color(_ hex: Int) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat(hex >> 16 & 255) / 255,
                                          CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, 1])!
}
func gradient(_ colors: [Int], from a: CGPoint, to b: CGPoint) {
    let gradient = CGGradient(colorsSpace: rgb, colors: colors.map(color) as CFArray, locations: nil)!
    ctx.drawLinearGradient(gradient, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

gradient([0x244462, 0x112339, 0x08121E], from: .zero, to: CGPoint(x: 740, y: 1040))
let outer = CGRect(x: 148, y: 206, width: 728, height: 544)
let inner = outer.insetBy(dx: 58, dy: 58)
ctx.saveGState()
ctx.addPath(rounded(outer, 112))
ctx.addPath(rounded(inner, 55))
ctx.clip(using: .evenOdd)
gradient([0xBBFFF4, 0x67EBD0, 0x32C3C5], from: CGPoint(x: 200, y: 240), to: CGPoint(x: 685, y: 750))
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(rounded(inner.insetBy(dx: 30, dy: 30), 34))
ctx.clip()
gradient([0x215267, 0x226074, 0x256979], from: CGPoint(x: 518, y: 340), to: CGPoint(x: 490, y: 750))
ctx.restoreGState()

let pointer = CGMutablePath()
pointer.move(to: CGPoint(x: 514, y: 463))
for (x, y): (CGFloat, CGFloat) in [(870, 604), (730, 656), (859, 791), (786, 864), (655, 731), (601, 869)] {
    pointer.addLine(to: CGPoint(x: x, y: y))
}
pointer.closeSubpath()
ctx.setLineJoin(.round)
ctx.setLineWidth(70)
ctx.setStrokeColor(color(0x0F1E30))
ctx.addPath(pointer)
ctx.strokePath()
ctx.addPath(pointer)
ctx.setFillColor(color(0xF5FFFD))
ctx.setStrokeColor(color(0xF5FFFD))
ctx.setLineWidth(16)
ctx.drawPath(using: .fillStroke)

let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("TailRemote/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let dest = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest))
