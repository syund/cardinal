// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

// Makes one App Store picture: a headline above a screenshot in a device frame, on the colors of
// a theme. The screenshot runs off the bottom edge, so the headline gets the room and the screen
// stays large.
//
// Usage: xcrun swift Tools/store_image.swift --out OUT.png --device phone|tablet|duo-outer|duo-inner \
//          --theme THEME \
//          --headline "Plan the flights to finish your passport" SHOT.png
//

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("store_image: \(message)\n".utf8))
    exit(1)
}

// MARK: Arguments

var out: URL?
var device = "phone"
var theme = "cardinalDogwood"
var headline = ""
var shot: URL?

var arguments = CommandLine.arguments.dropFirst()
while let argument = arguments.popFirst() {
    switch argument {
    case "--out": out = arguments.popFirst().map { URL(fileURLWithPath: $0) }
    case "--device": device = arguments.popFirst() ?? ""
    case "--theme": theme = arguments.popFirst() ?? ""
    case "--headline": headline = arguments.popFirst() ?? ""
    default: shot = URL(fileURLWithPath: argument)
    }
}
guard let out, let shot, !headline.isEmpty else {
    fail(
        "usage: store_image.swift --out OUT.png --device phone|tablet|duo-outer|duo-inner "
            + "--theme THEME --headline TEXT SHOT.png")
}

// MARK: Look

struct Look {
    /// The gradient behind the headline, top then bottom.
    let top: UInt32
    let bottom: UInt32
    let headline: UInt32
}

// Each theme's own colors (App/Theme/Theme.swift). Dogwood's crimson, the cardinal's color, is
// the background for the whole set; the headline is white on it, 6.3:1.
let looks: [String: Look] = [
    "cardinalDogwood": Look(top: 0xB3122E, bottom: 0x8A0E24, headline: 0xFFFFFF),
    "chesapeakeNight": Look(top: 0x16344A, bottom: 0x0E2433, headline: 0xEAF1F5),
    "blueRidgeDusk": Look(top: 0x1D2E50, bottom: 0x14213A, headline: 0xF4ECE3),
    "sectional": Look(top: 0xF2ECD9, bottom: 0xE6DEC2, headline: 0x22252B),
]
guard let look = looks[theme] else { fail("unknown theme \(theme)") }

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

// MARK: Layout

struct Layout {
    let size: CGSize
    /// The screen's width as a share of the picture's.
    let screenShare: CGFloat
    /// The screen's corner radius as a share of its width.
    let cornerShare: CGFloat
    /// The same for the left corners, where they differ.
    var leftCornerShare: CGFloat?
    /// The bezel around the screen, as a share of the screen's width.
    let bezelShare: CGFloat
    /// Where the screen starts, from the top, as a share of the picture's height.
    let screenTop: CGFloat
    let headlineSize: CGFloat
}

let layout: Layout
switch device {
case "phone":
    layout = Layout(
        size: CGSize(width: 1320, height: 2868), screenShare: 0.78, cornerShare: 0.125, bezelShare: 0.016,
        screenTop: 0.19, headlineSize: 124)
case "tablet":
    layout = Layout(
        size: CGSize(width: 2064, height: 2752), screenShare: 0.84, cornerShare: 0.032, bezelShare: 0.012,
        screenTop: 0.2, headlineSize: 146)
// The iPhone Duo's two screens, at the sizes App Store Connect takes: the cover screen, 1398 x 2034,
// and the unfolded inner screen in landscape, 2853 x 2007. The corners are those of the simulator's
// screen masks: the cover's are almost square on the left, along the hinge.
case "duo-outer":
    layout = Layout(
        size: CGSize(width: 1398, height: 2034), screenShare: 0.8, cornerShare: 0.106, leftCornerShare: 0.0144,
        bezelShare: 0.016,
        screenTop: 0.225, headlineSize: 112)
case "duo-inner":
    layout = Layout(
        size: CGSize(width: 2853, height: 2007), screenShare: 0.8, cornerShare: 0.047, bezelShare: 0.01,
        screenTop: 0.175, headlineSize: 120)
default: fail("device must be phone, tablet, duo-outer or duo-inner")
}

func load(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { fail("can't read \(url.path)") }
    return image
}
let image = load(shot)

let width = Int(layout.size.width)
let height = Int(layout.size.height)
guard
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
else { fail("can't make a \(width) x \(height) picture") }
context.interpolationQuality = .high

// CoreGraphics counts y from the bottom; `top` converts a distance from the top edge.
func top(_ distance: CGFloat) -> CGFloat { layout.size.height - distance }

// Background.
let gradient = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(look.top), color(look.bottom)] as CFArray,
    locations: [0, 1])!
context.drawLinearGradient(
    gradient, start: CGPoint(x: 0, y: top(0)), end: CGPoint(x: 0, y: 0), options: [])

// MARK: Text

func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, hex: UInt32, maxHeight: CGFloat, topEdge: CGFloat)
    -> CGFloat
{
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineHeightMultiple = 1.04
    style.lineBreakMode = .byWordWrapping
    let maxWidth = layout.size.width * 0.86
    var fontSize = size
    var attributed: NSAttributedString
    var box: CGRect
    // The largest size at which the text fits the room it has.
    repeat {
        attributed = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: fontSize, weight: weight),
                .foregroundColor: NSColor(cgColor: color(hex))!, .paragraphStyle: style,
            ])
        box = attributed.boundingRect(
            with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
        if box.height <= maxHeight { break }
        fontSize -= 2
    } while fontSize > 20
    // The narrowest column that keeps the same number of lines, so no line is left with one short word.
    var column = maxWidth
    while column > maxWidth / 2 {
        let narrower = attributed.boundingRect(
            with: CGSize(width: column - 10, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
        guard narrower.height <= box.height, narrower.width <= column - 10 else { break }
        column -= 10
    }
    let rect = CGRect(
        x: (layout.size.width - column) / 2, y: top(topEdge) - ceil(box.height), width: column,
        height: ceil(box.height))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    attributed.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
    NSGraphicsContext.restoreGraphicsState()
    return topEdge + ceil(box.height)
}

let margin = layout.size.height * 0.05
let cursor = draw(
    headline, size: layout.headlineSize, weight: .heavy, hex: look.headline,
    maxHeight: layout.headlineSize * 3.2, topEdge: margin)
guard cursor < layout.size.height * layout.screenTop else {
    fail("the headline reaches \(Int(cursor)) pixels down and runs into the screen; shorten it")
}

// MARK: Device

let screenWidth = layout.size.width * layout.screenShare
let screenHeight = screenWidth * CGFloat(image.height) / CGFloat(image.width)
let screenX = (layout.size.width - screenWidth) / 2
let screenTopEdge = layout.size.height * layout.screenTop
let screen = CGRect(x: screenX, y: top(screenTopEdge) - screenHeight, width: screenWidth, height: screenHeight)
let bezel = screenWidth * layout.bezelShare
let radius = screenWidth * layout.cornerShare
let leftRadius = screenWidth * (layout.leftCornerShare ?? layout.cornerShare)

/// A rectangle whose left and right corners are rounded by different amounts.
func outline(_ rect: CGRect, left: CGFloat, right: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
    let corners = [
        (CGPoint(x: rect.maxX, y: rect.maxY), right), (CGPoint(x: rect.maxX, y: rect.minY), right),
        (CGPoint(x: rect.minX, y: rect.minY), left), (CGPoint(x: rect.minX, y: rect.maxY), left),
    ]
    for (index, (corner, radius)) in corners.enumerated() {
        let next = index + 1 < corners.count ? corners[index + 1].0 : CGPoint(x: rect.midX, y: rect.maxY)
        path.addArc(tangent1End: corner, tangent2End: next, radius: radius)
    }
    path.closeSubpath()
    return path
}

// The shadow and the bezel.
let frame = screen.insetBy(dx: -bezel, dy: -bezel)
let frameShape = outline(frame, left: leftRadius + bezel, right: radius + bezel)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -26), blur: 90, color: color(0x000000, alpha: 0.42))
context.setFillColor(color(0x0B0B0D))
context.addPath(frameShape)
context.fillPath()
context.restoreGState()

// The screen, with its rounded corners.
context.saveGState()
context.addPath(outline(screen, left: leftRadius, right: radius))
context.clip()
context.draw(image, in: screen)
context.restoreGState()

// MARK: Write

guard let picture = context.makeImage(),
    let destination = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fail("can't write \(out.path)") }
CGImageDestinationAddImage(destination, picture, nil)
guard CGImageDestinationFinalize(destination) else { fail("can't write \(out.path)") }
