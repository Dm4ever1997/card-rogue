import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Fast, razor-clean alpha cutout, enclosed white-pocket cleaner, multi-ring anti-halo defringer,
// and straight-alpha RGB edge-bleed pipeline for Hades-style dark-ink assets.
// Usage:
//   swift tools/cutout_clean.swift --units
//   swift tools/cutout_clean.swift --frames
//   swift tools/cutout_clean.swift --hud
//   swift tools/cutout_clean.swift --qa-units <out_png>
//   swift tools/cutout_clean.swift --qa-hud <out_png>
//   swift tools/cutout_clean.swift --compose-grid <out_png> <img1> <img2> <img3> <img4>

let projectRoot = ProcessInfo.processInfo.environment["CARD_ROGUE_ROOT"] ?? FileManager.default.currentDirectoryPath
let unitsRawDir = "\(projectRoot)/assets/art/units_raw"
let unitsOutDir = "\(projectRoot)/assets/art/units"
let uiDir = "\(projectRoot)/assets/art/ui"
let uiRawDir = "\(projectRoot)/assets/art/ui/raw"

struct RgbaImage {
    let width: Int
    let height: Int
    var px: [UInt8] // straight RGBA, 4 bytes per pixel
}

func loadRgbaImage(path: String) -> RgbaImage? {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fputs("ERROR: Failed to load \(path)\n", stderr)
        return nil
    }
    let w = cg.width
    let h = cg.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
        fputs("ERROR: Failed to create CGContext for \(path)\n", stderr)
        return nil
    }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    // Unpremultiply so we work strictly in straight alpha
    for i in stride(from: 0, to: buf.count, by: 4) {
        let a = buf[i + 3]
        if a > 0 && a < 255 {
            let af = Float(a) / 255.0
            buf[i + 0] = UInt8(min(255, max(0, Int((Float(buf[i + 0]) / af).rounded()))))
            buf[i + 1] = UInt8(min(255, max(0, Int((Float(buf[i + 1]) / af).rounded()))))
            buf[i + 2] = UInt8(min(255, max(0, Int((Float(buf[i + 2]) / af).rounded()))))
        }
    }
    return RgbaImage(width: w, height: h, px: buf)
}

func saveStraightRgbaPng(_ img: RgbaImage, path: String) -> Bool {
    let url = URL(fileURLWithPath: path)
    let cs = CGColorSpaceCreateDeviceRGB()
    var copy = img.px
    let data = Data(bytes: &copy, count: copy.count)
    guard let provider = CGDataProvider(data: data as CFData) else { return false }
    // Straight (non-premultiplied) alpha preserves edge-bleed RGB inside a==0 pixels!
    let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
    guard let cg = CGImage(
        width: img.width,
        height: img.height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: img.width * 4,
        space: cs,
        bitmapInfo: info,
        provider: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent
    ) else { return false }
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        return false
    }
    CGImageDestinationAddImage(dest, cg, nil)
    return CGImageDestinationFinalize(dest)
}

@inline(__always)
func rgbFloat(_ img: RgbaImage, _ idx: Int) -> (Float, Float, Float) {
    let o = idx * 4
    return (Float(img.px[o]) / 255.0, Float(img.px[o + 1]) / 255.0, Float(img.px[o + 2]) / 255.0)
}

@inline(__always)
func whiteDist(_ r: Float, _ g: Float, _ b: Float) -> Float {
    let dr = 1.0 - r, dg = 1.0 - g, db = 1.0 - b
    return sqrt(dr * dr + dg * dg + db * db)
}

@inline(__always)
func colorSat(_ r: Float, _ g: Float, _ b: Float) -> Float {
    let mx = max(r, max(g, b))
    let mn = min(r, min(g, b))
    if mx <= 0.0001 { return 0.0 }
    return (mx - mn) / mx
}

@inline(__always)
func colorLuma(_ r: Float, _ g: Float, _ b: Float) -> Float {
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

@inline(__always)
func rgbDist(_ r1: Float, _ g1: Float, _ b1: Float, _ r2: Float, _ g2: Float, _ b2: Float) -> Float {
    let dr = r1 - r2, dg = g1 - g2, db = b1 - b2
    return sqrt(dr * dr + dg * dg + db * db)
}

func bleedForegroundRgb(_ img: inout RgbaImage, iterations: Int) {
    let w = img.width
    let h = img.height
    let n = w * h
    var valid = [Bool](repeating: false, count: n)
    for i in 0..<n {
        if img.px[i * 4 + 3] >= 230 {
            valid[i] = true
        }
    }
    var nextValid = valid
    var nextPx = img.px
    let dx = [1, -1, 0, 0, 1, -1, 1, -1]
    let dy = [0, 0, 1, -1, 1, 1, -1, -1]

    for iter in 0..<iterations {
        var changed = false
        for y in 0..<h {
            let row = y * w
            for x in 0..<w {
                let idx = row + x
                if valid[idx] { continue }
                var sr: Float = 0, sg: Float = 0, sb: Float = 0, cnt: Float = 0
                for k in 0..<8 {
                    let nx = x + dx[k]
                    let ny = y + dy[k]
                    if nx >= 0 && nx < w && ny >= 0 && ny < h {
                        let nidx = ny * w + nx
                        if valid[nidx] {
                            let o = nidx * 4
                            sr += Float(img.px[o])
                            sg += Float(img.px[o + 1])
                            sb += Float(img.px[o + 2])
                            cnt += 1.0
                        }
                    }
                }
                if cnt > 0 {
                    let ar = sr / cnt, ag = sg / cnt, ab = sb / cnt
                    let o = idx * 4
                    let a = img.px[o + 3]
                    if a == 0 {
                        nextPx[o] = UInt8(min(255, max(0, Int(ar.rounded()))))
                        nextPx[o + 1] = UInt8(min(255, max(0, Int(ag.rounded()))))
                        nextPx[o + 2] = UInt8(min(255, max(0, Int(ab.rounded()))))
                    } else if iter == 0 && a < 180 {
                        // Gently pull semi-transparent edge pixels toward solid foreground color to crush bright white matte fringe
                        let mixSolid: Float = a < 128 ? 0.72 : 0.45
                        let curR = Float(img.px[o]), curG = Float(img.px[o + 1]), curB = Float(img.px[o + 2])
                        let luma = (0.2126 * curR + 0.7152 * curG + 0.0722 * curB) / 255.0
                        let pull = luma > 0.50 ? max(mixSolid, 0.78) : mixSolid
                        nextPx[o] = UInt8(min(255, max(0, Int((curR * (1.0 - pull) + ar * pull).rounded()))))
                        nextPx[o + 1] = UInt8(min(255, max(0, Int((curG * (1.0 - pull) + ag * pull).rounded()))))
                        nextPx[o + 2] = UInt8(min(255, max(0, Int((curB * (1.0 - pull) + ab * pull).rounded()))))
                    }
                    nextValid[idx] = true
                    changed = true
                }
            }
        }
        img.px = nextPx
        valid = nextValid
        if !changed { break }
    }
}

func defringeAndChoke(_ img: inout RgbaImage, maxDist: Int = 3) {
    let w = img.width
    let h = img.height
    let n = w * h
    var dist = [Int](repeating: 99, count: n)
    var q = [Int]()
    q.reserveCapacity(n / 4)
    for i in 0..<n {
        if img.px[i * 4 + 3] == 0 {
            dist[i] = 0
            q.append(i)
        }
    }
    var head = 0
    while head < q.count {
        let idx = q[head]
        head += 1
        let d = dist[idx]
        if d >= maxDist { continue }
        let x = idx % w
        let y = idx / w
        let nbs = [
            x + 1 < w ? idx + 1 : -1,
            x - 1 >= 0 ? idx - 1 : -1,
            y + 1 < h ? idx + w : -1,
            y - 1 >= 0 ? idx - w : -1
        ]
        for ni in nbs {
            if ni >= 0 && dist[ni] > d + 1 {
                dist[ni] = d + 1
                q.append(ni)
            }
        }
    }

    for i in 0..<n {
        let d = dist[i]
        if d == 0 || d > maxDist { continue }
        let o = i * 4
        let aByte = img.px[o + 3]
        if aByte == 0 { continue }
        let r = Float(img.px[o]) / 255.0
        let g = Float(img.px[o + 1]) / 255.0
        let b = Float(img.px[o + 2]) / 255.0
        let luma = colorLuma(r, g, b)
        let sat = colorSat(r, g, b)
        let wd = whiteDist(r, g, b)
        var a = Float(aByte) / 255.0

        if d == 1 {
            // Distance 1px from transparent background: crush white/light-grey anti-alias halos!
            if luma > 0.78 && sat < 0.16 {
                a = 0.0
            } else if luma > 0.56 && sat < 0.20 {
                let ramp = min(1.0, max(0.0, (wd - 0.16) / 0.38))
                a = min(a, ramp * 0.55)
                let denom = max(a, 0.22)
                let nr = min(1.0, max(0.0, (r - (1.0 - a)) / denom))
                let ng = min(1.0, max(0.0, (g - (1.0 - a)) / denom))
                let nb = min(1.0, max(0.0, (b - (1.0 - a)) / denom))
                // Gently darken neutral halo fringe toward warm ink charcoal
                img.px[o] = UInt8(min(255, max(0, Int((nr * 0.65 * 255.0).rounded()))))
                img.px[o + 1] = UInt8(min(255, max(0, Int((ng * 0.62 * 255.0).rounded()))))
                img.px[o + 2] = UInt8(min(255, max(0, Int((nb * 0.58 * 255.0).rounded()))))
            } else if a < 0.99 {
                let denom = max(a, 0.20)
                let nr = min(1.0, max(0.0, (r - (1.0 - a)) / denom))
                let ng = min(1.0, max(0.0, (g - (1.0 - a)) / denom))
                let nb = min(1.0, max(0.0, (b - (1.0 - a)) / denom))
                img.px[o] = UInt8(min(255, max(0, Int((nr * 255.0).rounded()))))
                img.px[o + 1] = UInt8(min(255, max(0, Int((ng * 255.0).rounded()))))
                img.px[o + 2] = UInt8(min(255, max(0, Int((nb * 255.0).rounded()))))
            }
            img.px[o + 3] = UInt8(min(255, max(0, Int((a * 255.0).rounded()))))
        } else if d == 2 {
            // Distance 2px: strip residual bright neutral white fringe right outside dark ink lines
            if luma > 0.84 && sat < 0.14 {
                a = 0.0
                img.px[o + 3] = 0
            } else if luma > 0.72 && sat < 0.14 {
                let ramp = min(1.0, max(0.0, (0.86 - luma) / 0.16))
                a = min(a, ramp * 0.75)
                let dr = max(0.0, r * 0.70)
                let dg = max(0.0, g * 0.67)
                let db = max(0.0, b * 0.62)
                img.px[o] = UInt8(min(255, max(0, Int((dr * 255.0).rounded()))))
                img.px[o + 1] = UInt8(min(255, max(0, Int((dg * 255.0).rounded()))))
                img.px[o + 2] = UInt8(min(255, max(0, Int((db * 255.0).rounded()))))
                img.px[o + 3] = UInt8(min(255, max(0, Int((a * 255.0).rounded()))))
            }
        } else if d == 3 {
            if luma > 0.90 && sat < 0.10 {
                img.px[o + 3] = 0
            }
        }
    }
}

func cleanWhiteBgAsset(_ img: inout RgbaImage, holeMinPx: Int, strictHole: Bool, bleedIter: Int) -> (outer: Int, holes: Int, kept: Int) {
    let w = img.width
    let h = img.height
    let n = w * h
    var visited = [Bool](repeating: false, count: n)
    var q = [Int]()
    q.reserveCapacity(n / 2)

    let srcPx = img.px
    func isOuterBg(_ idx: Int) -> Bool {
        let o = idx * 4
        let r = Float(srcPx[o]) / 255.0
        let g = Float(srcPx[o + 1]) / 255.0
        let b = Float(srcPx[o + 2]) / 255.0
        let wd = whiteDist(r, g, b)
        let sat = colorSat(r, g, b)
        let luma = colorLuma(r, g, b)
        return (wd <= 0.16 && sat <= 0.15) || (luma >= 0.93 && sat <= 0.10)
    }

    // Seed all 4 borders
    for x in 0..<w {
        let top = x
        if !visited[top] && isOuterBg(top) { visited[top] = true; q.append(top) }
        let bot = (h - 1) * w + x
        if !visited[bot] && isOuterBg(bot) { visited[bot] = true; q.append(bot) }
    }
    for y in 1..<(h - 1) {
        let left = y * w
        if !visited[left] && isOuterBg(left) { visited[left] = true; q.append(left) }
        let right = y * w + (w - 1)
        if !visited[right] && isOuterBg(right) { visited[right] = true; q.append(right) }
    }

    var head = 0
    var outerCleared = 0
    while head < q.count {
        let idx = q[head]
        head += 1
        img.px[idx * 4 + 3] = 0
        outerCleared += 1
        let x = idx % w
        let y = idx / w
        let nbs = [
            x + 1 < w ? idx + 1 : -1,
            x - 1 >= 0 ? idx - 1 : -1,
            y + 1 < h ? idx + w : -1,
            y - 1 >= 0 ? idx - w : -1
        ]
        for ni in nbs {
            if ni >= 0 && !visited[ni] && isOuterBg(ni) {
                visited[ni] = true
                q.append(ni)
            }
        }
    }

    // Pass 2: interior enclosed white pockets with border luminance guard!
    var holeSeen = [Bool](repeating: false, count: n)
    var holesCleared = 0
    var holesKept = 0
    func isHoleCand(_ idx: Int) -> Bool {
        let o = idx * 4
        let r = Float(srcPx[o]) / 255.0
        let g = Float(srcPx[o + 1]) / 255.0
        let b = Float(srcPx[o + 2]) / 255.0
        let mn = min(r, min(g, b))
        let sat = colorSat(r, g, b)
        let luma = colorLuma(r, g, b)
        if strictHole {
            // Very pure white only (protects warm beige cloth highlights while catching baton strap hole!)
            return mn >= 0.85 && sat <= 0.11 && luma >= 0.89
        }
        return mn >= 0.84 && sat <= 0.14 && luma >= 0.88
    }

    for y in 1..<(h - 1) {
        for x in 1..<(w - 1) {
            let start = y * w + x
            if visited[start] || holeSeen[start] || !isHoleCand(start) { continue }
            var comp = [Int]()
            var hq = [start]
            holeSeen[start] = true
            var hh = 0
            var borderLumaSum: Float = 0
            var borderCount: Float = 0
            var darkBorderCount = 0
            while hh < hq.count {
                let ci = hq[hh]
                hh += 1
                comp.append(ci)
                let cx = ci % w
                let cy = ci / w
                let nbs = [
                    cx + 1 < w ? ci + 1 : -1,
                    cx - 1 >= 0 ? ci - 1 : -1,
                    cy + 1 < h ? ci + w : -1,
                    cy - 1 >= 0 ? ci - w : -1
                ]
                for ni in nbs {
                    if ni < 0 || visited[ni] { continue }
                    if !holeSeen[ni] {
                        if isHoleCand(ni) {
                            holeSeen[ni] = true
                            hq.append(ni)
                        } else {
                            let (br, bg, bb) = rgbFloat(img, ni)
                            let bl = colorLuma(br, bg, bb)
                            borderLumaSum += bl
                            borderCount += 1.0
                            if bl < 0.35 { darkBorderCount += 1 }
                        }
                    }
                }
            }
            if comp.count >= holeMinPx && borderCount > 0 {
                let meanBorder = borderLumaSum / borderCount
                let darkRatio = Float(darkBorderCount) / borderCount
                // Clear if surrounded by dark ink/metal/outline (not a light beige cloth highlight!)
                var pureWhitePixels = 0
                for ci in comp {
                    let co = ci * 4
                    if srcPx[co] >= 246 && srcPx[co + 1] >= 246 && srcPx[co + 2] >= 246 { pureWhitePixels += 1 }
                }
                let safeToClear: Bool
                if strictHole {
                    // Pure white core >= 40px inside dark baton wrist-strap (beige cloak never hits pure 246+ white!)
                    safeToClear = (pureWhitePixels >= 40 && meanBorder < 0.85) || (meanBorder < 0.56 && darkRatio >= 0.25)
                } else {
                    safeToClear = (meanBorder < 0.72 && (darkRatio >= 0.18 || meanBorder < 0.56)) || (comp.count >= 1200 && meanBorder < 0.78)
                }
                if safeToClear {
                    for ci in comp {
                        img.px[ci * 4 + 3] = 0
                        visited[ci] = true
                    }
                    holesCleared += comp.count
                } else {
                    holesKept += 1
                }
            }
        }
    }

    // Pass 3: Remove isolated 1-4px stray opaque specks floating in transparent air
    let aCopy = img.px
    for y in 1..<(h - 1) {
        for x in 1..<(w - 1) {
            let idx = y * w + x
            if aCopy[idx * 4 + 3] == 0 { continue }
            var solidNbs = 0
            for dy in -1...1 {
                for dx in -1...1 {
                    if dx == 0 && dy == 0 { continue }
                    if aCopy[((y + dy) * w + (x + dx)) * 4 + 3] > 20 { solidNbs += 1 }
                }
            }
            if solidNbs <= 1 {
                img.px[idx * 4 + 3] = 0
            }
        }
    }

    // Pass 4: Multi-ring anti-halo defringe + subtle choke
    defringeAndChoke(&img, maxDist: 3)

    // Pass 5: Crucial straight-alpha RGB color bleed into semi-transparent & a==0 pixels
    bleedForegroundRgb(&img, iterations: bleedIter)

    return (outerCleared, holesCleared, holesKept)
}

func cropWithPadding(_ img: RgbaImage, pad: Int) -> (cropped: RgbaImage, footRowNorm: Float)? {
    let w = img.width
    let h = img.height
    var minX = w, minY = h, maxX = -1, maxY = -1
    for y in 0..<h {
        let row = y * w
        for x in 0..<w {
            if img.px[(row + x) * 4 + 3] > 16 {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
    }
    if maxX < minX || maxY < minY { return nil }
    let x0 = max(0, minX - pad)
    let y0 = max(0, minY - pad)
    let x1 = min(w - 1, maxX + pad)
    let y1 = min(h - 1, maxY + pad)
    let cw = x1 - x0 + 1
    let ch = y1 - y0 + 1
    var out = [UInt8](repeating: 0, count: cw * ch * 4)
    for y in 0..<ch {
        let srcOff = ((y0 + y) * w + x0) * 4
        let dstOff = (y * cw) * 4
        out.replaceSubrange(dstOff..<(dstOff + cw * 4), with: img.px[srcOff..<(srcOff + cw * 4)])
    }
    let footNorm = Float(maxY - y0) / Float(max(1, ch - 1))
    return (RgbaImage(width: cw, height: ch, px: out), footNorm)
}

func runUnits() -> Int32 {
    let fm = FileManager.default
    guard let files = try? fm.contentsOfDirectory(atPath: unitsRawDir) else {
        fputs("ERROR: Cannot list \(unitsRawDir)\n", stderr)
        return 1
    }
    let pngs = files.filter { $0.hasSuffix(".png") }.sorted()
    var layout: [String: [String: Any]] = [:]

    for fn in pngs {
        let srcPath = "\(unitsRawDir)/\(fn)"
        let dstPath = "\(unitsOutDir)/\(fn)"
        guard var img = loadRgbaImage(path: srcPath) else { return 1 }
        let strict = (fn == "riot_unit.png") // extra guard for riot_unit's warm beige cloak highlights
        let stats = cleanWhiteBgAsset(&img, holeMinPx: 14, strictHole: strict, bleedIter: 10)
        guard let res = cropWithPadding(img, pad: 10) else {
            fputs("ERROR: Empty crop for \(fn)\n", stderr)
            return 1
        }
        guard saveStraightRgbaPng(res.cropped, path: dstPath) else {
            fputs("ERROR: Failed to save \(dstPath)\n", stderr)
            return 1
        }
        let key = (fn as NSString).deletingPathExtension
        let aspect = (Double(res.cropped.width) / Double(res.cropped.height) * 1000.0).rounded() / 1000.0
        let foot = (Double(res.footRowNorm) * 10000.0).rounded() / 10000.0
        layout[key] = [
            "file": fn,
            "width": res.cropped.width,
            "height": res.cropped.height,
            "aspect": aspect,
            "foot_row_norm": foot
        ]
        print("[UNIT \(fn)] \(img.width)x\(img.height) -> \(res.cropped.width)x\(res.cropped.height) outer=\(stats.outer) holes=\(stats.holes) kept=\(stats.kept) foot=\(foot)")
    }

    let jsonPath = "\(unitsOutDir)/unit_layout.json"
    guard let data = try? JSONSerialization.data(withJSONObject: layout, options: [.prettyPrinted, .sortedKeys]),
          (try? data.write(to: URL(fileURLWithPath: jsonPath))) != nil else {
        fputs("ERROR: Failed to write \(jsonPath)\n", stderr)
        return 1
    }
    print("Units complete: \(pngs.count) cleaned -> \(jsonPath)")
    return 0
}

func floodClearRef(_ img: inout RgbaImage, seeds: [(Int, Int)], ref: (Float, Float, Float), hardTol: Float, featherTol: Float, trackBounds: Bool) -> (cleared: Int, minX: Int, minY: Int, maxX: Int, maxY: Int) {
    let w = img.width
    let h = img.height
    var visited = [Bool](repeating: false, count: w * h)
    var q = [Int]()
    var boundary = [Int]()
    for (sx, sy) in seeds {
        if sx >= 0 && sx < w && sy >= 0 && sy < h {
            let idx = sy * w + sx
            if !visited[idx] { visited[idx] = true; q.append(idx) }
        }
    }
    var head = 0, cleared = 0
    var minX = w, minY = h, maxX = -1, maxY = -1
    while head < q.count {
        let idx = q[head]
        head += 1
        let (r, g, b) = rgbFloat(img, idx)
        let d = rgbDist(r, g, b, ref.0, ref.1, ref.2)
        if d <= hardTol {
            img.px[idx * 4 + 3] = 0
            cleared += 1
            let x = idx % w
            let y = idx / w
            if trackBounds {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
            let nbs = [
                x + 1 < w ? idx + 1 : -1,
                x - 1 >= 0 ? idx - 1 : -1,
                y + 1 < h ? idx + w : -1,
                y - 1 >= 0 ? idx - w : -1
            ]
            for ni in nbs {
                if ni >= 0 && !visited[ni] {
                    visited[ni] = true
                    q.append(ni)
                }
            }
        } else if d <= featherTol {
            boundary.append(idx)
        }
    }
    for bi in boundary {
        let (r, g, b) = rgbFloat(img, bi)
        let d = rgbDist(r, g, b, ref.0, ref.1, ref.2)
        let t = min(1.0, max(0.0, (d - hardTol) / max(0.0001, featherTol - hardTol)))
        let oldA = Float(img.px[bi * 4 + 3]) / 255.0
        img.px[bi * 4 + 3] = UInt8(min(255, max(0, Int((min(oldA, t) * 255.0).rounded()))))
    }
    return (cleared, minX, minY, maxX, maxY)
}

func runFrames() -> Int32 {
    let frames = ["attack", "defense", "special", "rare", "status"]
    var layout: [String: [String: Any]] = [:]
    for fname in frames {
        let srcPath = "\(uiDir)/card_frame_\(fname).png"
        let dstPath = "\(uiDir)/card_frame_\(fname)_cutout.png"
        guard var img = loadRgbaImage(path: srcPath) else { return 1 }
        let w = img.width
        let h = img.height
        let cavSeed = (Int((Float(w) * 0.50).rounded()), Int((Float(h) * 0.28).rounded()))
        let cavRef = rgbFloat(img, cavSeed.1 * w + cavSeed.0)
        let cornerRef = rgbFloat(img, 0)
        let cavRes = floodClearRef(&img, seeds: [cavSeed], ref: cavRef, hardTol: 0.11, featherTol: 0.18, trackBounds: true)
        let outRes = floodClearRef(&img, seeds: [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)], ref: cornerRef, hardTol: 0.11, featherTol: 0.18, trackBounds: false)
        defringeAndChoke(&img, maxDist: 2)
        bleedForegroundRgb(&img, iterations: 8)
        guard saveStraightRgbaPng(img, path: dstPath) else {
            fputs("ERROR: Failed to save \(dstPath)\n", stderr)
            return 1
        }
        let bw = cavRes.maxX - cavRes.minX + 1
        let bh = cavRes.maxY - cavRes.minY + 1
        layout[fname] = [
            "width": w,
            "height": h,
            "cavity_px": [cavRes.minX, cavRes.minY, bw, bh],
            "cavity_norm": [
                "left": (Double(cavRes.minX) / Double(w) * 10000.0).rounded() / 10000.0,
                "top": (Double(cavRes.minY) / Double(h) * 10000.0).rounded() / 10000.0,
                "width": (Double(bw) / Double(w) * 10000.0).rounded() / 10000.0,
                "height": (Double(bh) / Double(h) * 10000.0).rounded() / 10000.0
            ]
        ]
        print("[FRAME \(fname)] \(w)x\(h) cav=\(cavRes.cleared) out=\(outRes.cleared)")
    }
    let jsonPath = "\(uiDir)/frame_layout.json"
    guard let data = try? JSONSerialization.data(withJSONObject: layout, options: [.prettyPrinted, .sortedKeys]),
          (try? data.write(to: URL(fileURLWithPath: jsonPath))) != nil else {
        fputs("ERROR: Failed to write \(jsonPath)\n", stderr)
        return 1
    }
    print("Frames complete: 5 cleaned -> \(jsonPath)")
    return 0
}

func runHud() -> Int32 {
    let fm = FileManager.default
    guard let files = try? fm.contentsOfDirectory(atPath: uiRawDir) else {
        fputs("ERROR: Cannot list \(uiRawDir)\n", stderr)
        return 1
    }
    let imgs = files.filter { $0.hasSuffix(".png") || $0.hasSuffix(".jpg") || $0.hasSuffix(".jpeg") }.sorted()
    for fn in imgs {
        let base = (fn as NSString).deletingPathExtension
        let srcPath = "\(uiRawDir)/\(fn)"
        let dstPath = "\(uiDir)/\(base)_cutout.png"
        guard var img = loadRgbaImage(path: srcPath) else { return 1 }
        // For hud_ep_reactor, ensure center circular white window is cleared cleanly too!
        let stats = cleanWhiteBgAsset(&img, holeMinPx: 14, strictHole: false, bleedIter: 10)
        if base == "hud_ep_reactor" {
            let cx = img.width / 2
            let cy = img.height / 2
            let cidx = cy * img.width + cx
            if img.px[cidx * 4 + 3] > 0 {
                let cRef = rgbFloat(img, cidx)
                if colorLuma(cRef.0, cRef.1, cRef.2) > 0.72 {
                    _ = floodClearRef(&img, seeds: [(cx, cy)], ref: cRef, hardTol: 0.16, featherTol: 0.24, trackBounds: false)
                }
            }
            // Clear any remaining enclosed pure-white pocket inside corner gear teeth
            let rw = img.width
            let rh = img.height
            var gSeen = [Bool](repeating: false, count: rw * rh)
            for gy in 1..<(rh - 1) {
                for gx in 1..<(rw - 1) {
                    let gi = gy * rw + gx
                    if gSeen[gi] || img.px[gi * 4 + 3] == 0 { continue }
                    let (rr, gg, bb) = rgbFloat(img, gi)
                    if min(rr, min(gg, bb)) >= 0.88 && colorSat(rr, gg, bb) <= 0.10 {
                        var comp = [Int]()
                        var hq = [gi]
                        gSeen[gi] = true
                        var hh = 0
                        while hh < hq.count {
                            let ci = hq[hh]; hh += 1
                            comp.append(ci)
                            let px = ci % rw; let py = ci / rw
                            let nbs = [px + 1 < rw ? ci + 1 : -1, px - 1 >= 0 ? ci - 1 : -1, py + 1 < rh ? ci + rw : -1, py - 1 >= 0 ? ci - rw : -1]
                            for ni in nbs where ni >= 0 && !gSeen[ni] && img.px[ni * 4 + 3] > 0 {
                                let (nr, ng, nb) = rgbFloat(img, ni)
                                if min(nr, min(ng, nb)) >= 0.84 && colorSat(nr, ng, nb) <= 0.12 {
                                    gSeen[ni] = true; hq.append(ni)
                                }
                            }
                        }
                        if comp.count >= 20 {
                            for ci in comp { img.px[ci * 4 + 3] = 0 }
                        }
                    }
                }
            }
            defringeAndChoke(&img, maxDist: 2)
            bleedForegroundRgb(&img, iterations: 8)
        }
        guard let res = cropWithPadding(img, pad: 8) else {
            fputs("ERROR: Empty crop for \(fn)\n", stderr)
            return 1
        }
        guard saveStraightRgbaPng(res.cropped, path: dstPath) else {
            fputs("ERROR: Failed to save \(dstPath)\n", stderr)
            return 1
        }
        print("[HUD \(fn)] -> \(dstPath) \(res.cropped.width)x\(res.cropped.height) outer=\(stats.outer) holes=\(stats.holes)")
    }
    return 0
}

func makeCgFromPath(_ path: String) -> CGImage? {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

func saveCtxPng(_ ctx: CGContext, path: String) -> Bool {
    guard let cg = ctx.makeImage() else { return false }
    let url = URL(fileURLWithPath: path)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(dest, cg, nil)
    return CGImageDestinationFinalize(dest)
}

func drawAspectFit(_ ctx: CGContext, _ cg: CGImage, in rect: CGRect) {
    let iw = CGFloat(cg.width), ih = CGFloat(cg.height)
    let scale = min(rect.width / iw, rect.height / ih)
    let dw = iw * scale, dh = ih * scale
    let dx = rect.origin.x + (rect.width - dw) * 0.5
    let dy = rect.origin.y + (rect.height - dh) * 0.5
    ctx.draw(cg, in: CGRect(x: dx, y: dy, width: dw, height: dh))
}

func runQaUnits(outPath: String) -> Int32 {
    let fm = FileManager.default
    guard let files = try? fm.contentsOfDirectory(atPath: unitsOutDir) else { return 1 }
    let pngs = files.filter { $0.hasSuffix(".png") }.sorted()

    // 1920 x 1480 dark-foundry split QA contact sheet: 4x4 all units + bottom 4 zoomed hero crops
    let W = 1920, H = 1480
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 1 }

    // Split dark slate / deep crimson-brown background to expose white halos instantly
    ctx.setFillColor(red: 0.06, green: 0.08, blue: 0.11, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

    let cellW: CGFloat = CGFloat(W) / 4.0
    let cellH: CGFloat = 250.0
    for (i, fn) in pngs.enumerated() {
        if i >= 16 { break }
        let col = i % 4
        let row = i / 4
        let x = CGFloat(col) * cellW
        let y = CGFloat(H) - CGFloat(row + 1) * cellH
        // Alternate dark blue-black & deep ember-maroon checker halves behind each unit
        ctx.setFillColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 1.0)
        ctx.fill(CGRect(x: x + 4, y: y + 4, width: cellW * 0.5 - 4, height: cellH - 8))
        ctx.setFillColor(red: 0.24, green: 0.08, blue: 0.07, alpha: 1.0)
        ctx.fill(CGRect(x: x + cellW * 0.5, y: y + 4, width: cellW * 0.5 - 4, height: cellH - 8))
        if let cg = makeCgFromPath("\(unitsOutDir)/\(fn)") {
            drawAspectFit(ctx, cg, in: CGRect(x: x + 12, y: y + 12, width: cellW - 24, height: cellH - 24))
        }
    }

    // Bottom zoomed close-up row (480px tall): 417, riot_unit, boss_smelter, obstacle_barrel
    let zooms: [(String, CGRect)] = [
        ("unit_player_417.png", CGRect(x: 0.05, y: 0.50, width: 0.65, height: 0.45)), // scarf + prosthetic gaps
        ("riot_unit.png", CGRect(x: 0.00, y: 0.30, width: 0.60, height: 0.55)),       // hood + baton strap
        ("boss_smelter.png", CGRect(x: 0.15, y: 0.05, width: 0.70, height: 0.55)),    // chains + legs truss
        ("obstacle_barrel.png", CGRect(x: 0.02, y: 0.60, width: 0.96, height: 0.40)), // valve spokes + handles
    ]
    for (idx, (fn, cropNorm)) in zooms.enumerated() {
        let zx = CGFloat(idx) * cellW
        let zy: CGFloat = 0
        ctx.setFillColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1.0)
        ctx.fill(CGRect(x: zx + 4, y: zy + 4, width: cellW - 8, height: 472))
        if let cg = makeCgFromPath("\(unitsOutDir)/\(fn)") {
            let iw = CGFloat(cg.width), ih = CGFloat(cg.height)
            let cr = CGRect(
                x: cropNorm.origin.x * iw,
                y: (1.0 - cropNorm.origin.y - cropNorm.height) * ih,
                width: cropNorm.width * iw,
                height: cropNorm.height * ih
            )
            if let sub = cg.cropping(to: cr) {
                drawAspectFit(ctx, sub, in: CGRect(x: zx + 12, y: zy + 12, width: cellW - 24, height: 456))
            }
        }
    }
    return saveCtxPng(ctx, path: outPath) ? 0 : 1
}

func runQaHud(outPath: String) -> Int32 {
    let fm = FileManager.default
    guard let files = try? fm.contentsOfDirectory(atPath: uiDir) else { return 1 }
    let pngs = files.filter { $0.hasPrefix("hud_") && $0.hasSuffix("_cutout.png") }.sorted()
    let W = 1600, H = 900
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 1 }
    ctx.setFillColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    let cellW: CGFloat = 800, cellH: CGFloat = 450
    for (i, fn) in pngs.enumerated() {
        if i >= 4 { break }
        let x = CGFloat(i % 2) * cellW
        let y = CGFloat(H) - CGFloat(i / 2 + 1) * cellH
        ctx.setFillColor(red: 0.22, green: 0.08, blue: 0.07, alpha: 1.0)
        ctx.fill(CGRect(x: x + cellW * 0.5, y: y + 10, width: cellW * 0.5 - 10, height: cellH - 20))
        if let cg = makeCgFromPath("\(uiDir)/\(fn)") {
            drawAspectFit(ctx, cg, in: CGRect(x: x + 20, y: y + 20, width: cellW - 40, height: cellH - 40))
        }
    }
    return saveCtxPng(ctx, path: outPath) ? 0 : 1
}

func runComposeGrid(outPath: String, paths: [String]) -> Int32 {
    if paths.count < 4 { return 1 }
    let W = 1920, H = 1080
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 1 }
    ctx.setFillColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    let cw: CGFloat = 954, ch: CGFloat = 534
    let slots = [(4, 542), (962, 542), (4, 4), (962, 4)]
    for i in 0..<4 {
        if let cg = makeCgFromPath(paths[i]) {
            ctx.draw(cg, in: CGRect(x: CGFloat(slots[i].0), y: CGFloat(slots[i].1), width: cw, height: ch))
        }
    }
    return saveCtxPng(ctx, path: outPath) ? 0 : 1
}

let args = CommandLine.arguments
if args.count < 2 {
    fputs("Usage: cutout_clean.swift --units|--frames|--hud|--qa-units <out>|--qa-hud <out>|--compose-grid <out> <p1> <p2> <p3> <p4>\n", stderr)
    exit(1)
}
switch args[1] {
case "--units": exit(runUnits())
case "--frames": exit(runFrames())
case "--hud": exit(runHud())
case "--qa-units": exit(runQaUnits(outPath: args[2]))
case "--qa-hud": exit(runQaHud(outPath: args[2]))
case "--compose-grid": exit(runComposeGrid(outPath: args[2], paths: Array(args[3...])))
default: exit(1)
}
