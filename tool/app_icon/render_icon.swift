// Renders the Bassdrive app icon at any size with Core Graphics.
//
//   swift tool/app_icon/render_icon.swift <variant> <size> <out.png>
//
// Variants:
//   macos       Big Sur grid: 824px squircle on a 1024 canvas, drop shadow.
//   rounded     The squircle filling the whole canvas (Windows).
//   square      Full-bleed square (iOS, Android legacy, web). The OS masks it.
//   maskable    Full-bleed square with the signal inside the web mask.
//   foreground  Transparent signal within the Android adaptive safe zone.
//   launch      Transparent signal for native launch screens.

import AppKit
import CoreGraphics
import Foundation

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
  CGColor(
    srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
    green: CGFloat((hex >> 8) & 0xFF) / 255,
    blue: CGFloat(hex & 0xFF) / 255,
    alpha: alpha)
}

let background = rgb(0x151413)
let signal = rgb(0xFFCE48)

let args = CommandLine.arguments
guard args.count == 4, let size = Int(args[2]) else {
  FileHandle.standardError.write("usage: render_icon.swift <variant> <size> <out.png>\n".data(using: .utf8)!)
  exit(64)
}
let variant = args[1]
let outPath = args[3]

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(
  data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

// Work in a 1024 unit canvas with y pointing down.
let unit = CGFloat(size) / 1024
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: unit, y: -unit)

/// Apple-style continuous corner: a superellipse fills the rect.
func squircle(_ rect: CGRect, exponent n: CGFloat = 5) -> CGPath {
  let path = CGMutablePath()
  let cx = rect.midX, cy = rect.midY, a = rect.width / 2, b = rect.height / 2
  let steps = 720
  for i in 0...steps {
    let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
    let c = cos(t), s = sin(t)
    let x = cx + a * copysign(pow(abs(c), 2 / n), c)
    let y = cy + b * copysign(pow(abs(s), 2 / n), s)
    if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
  }
  path.closeSubpath()
  return path
}

// The five levels from the Shortwave wordmark, leaning eight degrees.
func drawSignal(width: CGFloat, solid: Bool = false) {
  ctx.saveGState()
  ctx.translateBy(x: 512, y: 512)
  ctx.scaleBy(x: width / 110, y: width / 110)
  ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.14, d: 1, tx: 0, ty: 0))
  let barWidth: CGFloat = size <= 32 ? 16 : 14
  for (i, height) in [CGFloat(34), 76, 110, 76, 34].enumerated() {
    ctx.addRect(CGRect(x: CGFloat(i - 2) * 24 - barWidth / 2, y: -height / 2,
                       width: barWidth, height: height))
  }
  ctx.clip()
  if solid || size <= 32 {
    ctx.setFillColor(signal)
    ctx.fill(CGRect(x: -60, y: -60, width: 120, height: 120))
  } else {
    let gold = CGGradient(colorsSpace: space,
        colors: [rgb(0xFFEC9D), signal, rgb(0xFF872D)] as CFArray, locations: [0, 0.48, 1])!
    ctx.drawLinearGradient(gold, start: CGPoint(x: 0, y: -55), end: CGPoint(x: 0, y: 55),
                           options: [])
  }
  ctx.restoreGState()
}

func drawBody(_ shape: CGPath, _ rect: CGRect) {
  ctx.saveGState()
  ctx.addPath(shape)
  ctx.clip()
  let sky = CGGradient(colorsSpace: space,
      colors: [rgb(0x37302B), background, rgb(0x0E0D0C)] as CFArray, locations: [0, 0.62, 1])!
  ctx.drawLinearGradient(sky, start: CGPoint(x: 512, y: rect.minY),
                         end: CGPoint(x: 512, y: rect.maxY), options: [])
  ctx.restoreGState()
}

switch variant {
case "macos":
  // Big Sur grid: 824pt body, 100pt margin, body sits 10pt above centre of shadow.
  let body = CGRect(x: 100, y: 100, width: 824, height: 824)
  let shape = squircle(body)
  ctx.saveGState()
  ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 20, color: rgb(0x000000, 0.35))
  ctx.addPath(shape)
  ctx.setFillColor(background)
  ctx.fillPath()
  ctx.restoreGState()
  drawBody(shape, body)
  drawSignal(width: 824 * 0.72)
  // Hairline edge so the icon holds its shape on a dark Dock.
  ctx.addPath(squircle(body.insetBy(dx: 1.5, dy: 1.5)))
  ctx.setStrokeColor(rgb(0xFFFFFF, 0.08))
  ctx.setLineWidth(3)
  ctx.strokePath()
case "rounded":
  let body = CGRect(x: 0, y: 0, width: 1024, height: 1024)
  drawBody(squircle(body), body)
  drawSignal(width: 738)
case "square":
  let body = CGRect(x: 0, y: 0, width: 1024, height: 1024)
  drawBody(CGPath(rect: body, transform: nil), body)
  drawSignal(width: 738)
case "maskable":
  let body = CGRect(x: 0, y: 0, width: 1024, height: 1024)
  drawBody(CGPath(rect: body, transform: nil), body)
  drawSignal(width: 650)
case "foreground":
  drawSignal(width: 550)
case "launch":
  drawSignal(width: 900, solid: true)
default:
  FileHandle.standardError.write("unknown variant \(variant)\n".data(using: .utf8)!)
  exit(64)
}

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outPath))
