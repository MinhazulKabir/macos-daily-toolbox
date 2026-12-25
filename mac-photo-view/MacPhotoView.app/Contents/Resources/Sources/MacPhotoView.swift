// MacPhotoView 2.2 Studio — Zero-Dependency Native macOS Photo Viewer & Quick Studio
// Pure Apple Swift 5 + AppKit + CoreImage + ImageIO + UniformTypeIdentifiers.
// Strictly folder-scoped browsing + Interactive Crop + 12 GPU Filters + Auto-Enhance + Before/After Compare + RGB Histogram.

import AppKit
import Darwin
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Models & Enums

enum SortMode: String, CaseIterable {
    case nameAsc = "name_asc"
    case nameDesc = "name_desc"
    case dateDesc = "date_desc"
    case dateAsc = "date_asc"
    case sizeDesc = "size_desc"
    case sizeAsc = "size_asc"

    var title: String {
        switch self {
        case .nameAsc: return "Name (A → Z)"
        case .nameDesc: return "Name (Z → A)"
        case .dateDesc: return "Date Modified (Newest)"
        case .dateAsc: return "Date Modified (Oldest)"
        case .sizeDesc: return "File Size (Largest)"
        case .sizeAsc: return "File Size (Smallest)"
        }
    }
}

enum FilterPreset: String, CaseIterable {
    case original = "Original"
    case vivid = "Vivid"
    case warm = "Warm"
    case cool = "Cool"
    case golden = "Golden"
    case dramatic = "Dramatic"
    case mono = "B&W"
    case noir = "Noir"
    case chrome = "Chrome"
    case fade = "Fade"
    case sepia = "Sepia"
    case vignette = "Vignette"
}

enum CropAspect: String, CaseIterable {
    case free = "Free"
    case square = "1:1"
    case fourThree = "4:3"
    case threeTwo = "3:2"
    case sixteenNine = "16:9"
    case nineSixteen = "9:16"

    var ratio: CGFloat? {
        switch self {
        case .free: return nil
        case .square: return 1.0
        case .fourThree: return 4.0 / 3.0
        case .threeTwo: return 3.0 / 2.0
        case .sixteenNine: return 16.0 / 9.0
        case .nineSixteen: return 9.0 / 16.0
        }
    }
}

struct EditState: Equatable {
    var rotationDeg: Int = 0
    var flipH: Bool = false
    var flipV: Bool = false
    var normalizedCrop: CGRect? = nil
    var autoEnhance: Bool = false
    var filter: FilterPreset = .original
    var brightness: Double = 0.0
    var contrast: Double = 1.0
    var saturation: Double = 1.0
    var sharpness: Double = 0.0

    var isDefault: Bool {
        return (rotationDeg % 360 == 0)
            && !flipH
            && !flipV
            && normalizedCrop == nil
            && !autoEnhance
            && filter == .original
            && abs(brightness) < 0.005
            && abs(contrast - 1.0) < 0.005
            && abs(saturation - 1.0) < 0.005
            && abs(sharpness) < 0.005
    }
}

// MARK: - Image Engine (ImageIO + CoreImage)

enum ImageUtils {
    static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static let supportedExtensions: Set<String> = [
        "jpg", "jpeg", "png", "webp", "gif", "bmp", "tif", "tiff",
        "heic", "heif", "raw", "dng", "cr2", "nef", "arw"
    ]

    static func bundledAssetURL(named filename: String) -> URL? {
        if let res = Bundle.main.resourceURL {
            let direct = res.appendingPathComponent("Assets").appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: direct.path) { return direct }
        }
        let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let fallback = exeDir.deletingLastPathComponent().appendingPathComponent("Resources/Assets").appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    static func isSupportedImage(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
            return false
        }
        guard !url.lastPathComponent.hasPrefix(".") else { return false }
        return supportedExtensions.contains(url.pathExtension.lowercased())
    }

    /// Scans ONLY immediate image files inside `folderURL` (strictly non-recursive).
    static func scanFolder(_ folderURL: URL, sortMode: SortMode) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else {
            return []
        }

        let images = entries.filter { url in
            let rv = try? url.resourceValues(forKeys: [.isRegularFileKey])
            guard rv?.isRegularFile == true else { return false }
            return supportedExtensions.contains(url.pathExtension.lowercased())
        }

        switch sortMode {
        case .nameAsc:
            return images.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        case .nameDesc:
            return images.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
        case .dateDesc:
            return images.sorted { modDate($0) > modDate($1) }
        case .dateAsc:
            return images.sorted { modDate($0) < modDate($1) }
        case .sizeDesc:
            return images.sorted { fileSize($0) > fileSize($1) }
        case .sizeAsc:
            return images.sorted { fileSize($0) < fileSize($1) }
        }
    }

    static func modDate(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    static func makeThumbnail(for url: URL, maxPixel: Int = 160) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
    }

    /// Hardware-accelerated off-main-thread display decoder (pre-decodes CGImage via ImageIO, preserves GIF animation).
    static func loadDisplayImage(for url: URL, maxPixel: Int = 4096) -> NSImage? {
        if url.pathExtension.lowercased() == "gif" {
            return NSImage(contentsOf: url)
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return NSImage(contentsOf: url)
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        if let cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
            return NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
        }
        let fullOpts: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
        if let cgImg = CGImageSourceCreateImageAtIndex(src, 0, fullOpts as CFDictionary) {
            return NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
        }
        return NSImage(contentsOf: url)
    }

    static func readMetadata(for url: URL) -> [(String, String)] {
        var rows: [(String, String)] = []
        rows.append(("File", url.lastPathComponent))
        rows.append(("Folder", url.deletingLastPathComponent().lastPathComponent))
        rows.append(("File Size", formatBytes(fileSize(url))))

        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        rows.append(("Modified", df.string(from: modDate(url))))
        rows.append(("Format", url.pathExtension.uppercased()))

        if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            let pw = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            let ph = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
            if pw > 0 && ph > 0 {
                let mp = Double(pw * ph) / 1_000_000.0
                rows.append(("Resolution", String(format: "%d × %d px (%.1f MP)", pw, ph, mp)))
            }
            if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                let make = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let model = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let cam = [make, model].filter { !$0.isEmpty }.joined(separator: " ")
                if !cam.isEmpty { rows.append(("Camera", cam)) }
            }
            if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                if let lens = exif[kCGImagePropertyExifLensModel] as? String, !lens.isEmpty {
                    rows.append(("Lens", lens))
                }
                if let dateTaken = exif[kCGImagePropertyExifDateTimeOriginal] as? String, !dateTaken.isEmpty {
                    rows.append(("Date Taken", dateTaken))
                }
                if let isos = exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber], let iso = isos.first {
                    rows.append(("ISO", "ISO \(iso.intValue)"))
                }
                if let fnum = exif[kCGImagePropertyExifFNumber] as? NSNumber {
                    rows.append(("Aperture", String(format: "f/%.1f", fnum.doubleValue)))
                }
                if let exp = exif[kCGImagePropertyExifExposureTime] as? NSNumber {
                    let val = exp.doubleValue
                    if val > 0 && val < 1.0 {
                        rows.append(("Shutter", "1/\(Int(round(1.0 / val))) s"))
                    } else if val > 0 {
                        rows.append(("Shutter", String(format: "%.2f s", val)))
                    }
                }
                if let fl = exif[kCGImagePropertyExifFocalLength] as? NSNumber {
                    rows.append(("Focal Length", String(format: "%.0f mm", fl.doubleValue)))
                }
            }
        }
        return rows
    }

    static func rotatedAndFlipped(_ source: NSImage, rotationDeg: Int, flipH: Bool, flipV: Bool) -> NSImage {
        let rot = ((rotationDeg % 360) + 360) % 360
        guard rot != 0 || flipH || flipV else { return source }
        let origSize = source.size
        guard origSize.width > 0 && origSize.height > 0 else { return source }

        let swapAxes = (rot == 90 || rot == 270)
        let targetSize = swapAxes ? NSSize(width: origSize.height, height: origSize.width) : origSize

        return NSImage(size: targetSize, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            NSGraphicsContext.current?.imageInterpolation = .high
            ctx.saveGState()
            ctx.translateBy(x: targetSize.width / 2.0, y: targetSize.height / 2.0)
            ctx.rotate(by: CGFloat(-rot) * .pi / 180.0)
            ctx.scaleBy(x: flipH ? -1.0 : 1.0, y: flipV ? -1.0 : 1.0)
            let drawRect = NSRect(
                x: -origSize.width / 2.0,
                y: -origSize.height / 2.0,
                width: origSize.width,
                height: origSize.height
            )
            source.draw(in: drawRect, from: .zero, operation: .copy, fraction: 1.0)
            ctx.restoreGState()
            return true
        }
    }

    static func processImage(_ source: NSImage, state: EditState) -> NSImage {
        if state.isDefault { return source }

        let oriented = rotatedAndFlipped(source, rotationDeg: state.rotationDeg, flipH: state.flipH, flipV: state.flipV)

        var cgImage = oriented.cgImage(forProposedRect: nil, context: nil, hints: nil)
        if cgImage == nil, let tiff = oriented.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            cgImage = rep.cgImage
        }
        guard let baseCG = cgImage else { return oriented }

        var ci = CIImage(cgImage: baseCG)

        // 1. Normalized Crop
        if let norm = state.normalizedCrop {
            let ext = ci.extent
            let cropRect = CGRect(
                x: ext.origin.x + norm.origin.x * ext.width,
                y: ext.origin.y + norm.origin.y * ext.height,
                width: max(2.0, norm.width * ext.width),
                height: max(2.0, norm.height * ext.height)
            ).intersection(ext)
            if !cropRect.isEmpty {
                ci = ci.cropped(to: cropRect)
            }
        }

        // 2. Apple CoreImage Auto-Enhance
        if state.autoEnhance {
            for autoFilter in ci.autoAdjustmentFilters() {
                autoFilter.setValue(ci, forKey: kCIInputImageKey)
                if let out = autoFilter.outputImage {
                    ci = out
                }
            }
        }

        // 3. Preset Filter
        switch state.filter {
        case .original:
            break
        case .vivid:
            if let f = CIFilter(name: "CIColorControls") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(1.38, forKey: kCIInputSaturationKey)
                f.setValue(1.10, forKey: kCIInputContrastKey)
                if let out = f.outputImage { ci = out }
            }
        case .warm:
            if let f = CIFilter(name: "CITemperatureAndTint") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
                f.setValue(CIVector(x: 4700, y: 0), forKey: "inputTargetNeutral")
                if let out = f.outputImage { ci = out }
            }
        case .cool:
            if let f = CIFilter(name: "CITemperatureAndTint") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
                f.setValue(CIVector(x: 8600, y: 0), forKey: "inputTargetNeutral")
                if let out = f.outputImage { ci = out }
            }
        case .golden:
            if let f = CIFilter(name: "CITemperatureAndTint") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
                f.setValue(CIVector(x: 4100, y: 20), forKey: "inputTargetNeutral")
                if let out = f.outputImage { ci = out }
            }
            if let f2 = CIFilter(name: "CIColorControls") {
                f2.setValue(ci, forKey: kCIInputImageKey)
                f2.setValue(1.20, forKey: kCIInputSaturationKey)
                f2.setValue(1.06, forKey: kCIInputContrastKey)
                if let out = f2.outputImage { ci = out }
            }
        case .dramatic:
            if let f = CIFilter(name: "CIColorControls") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(0.82, forKey: kCIInputSaturationKey)
                f.setValue(1.32, forKey: kCIInputContrastKey)
                f.setValue(-0.04, forKey: kCIInputBrightnessKey)
                if let out = f.outputImage { ci = out }
            }
            if let v = CIFilter(name: "CIVignette") {
                v.setValue(ci, forKey: kCIInputImageKey)
                v.setValue(1.1, forKey: kCIInputIntensityKey)
                v.setValue(1.8, forKey: kCIInputRadiusKey)
                if let out = v.outputImage { ci = out }
            }
        case .mono:
            if let f = CIFilter(name: "CIPhotoEffectMono") {
                f.setValue(ci, forKey: kCIInputImageKey)
                if let out = f.outputImage { ci = out }
            }
        case .noir:
            if let f = CIFilter(name: "CIPhotoEffectNoir") {
                f.setValue(ci, forKey: kCIInputImageKey)
                if let out = f.outputImage { ci = out }
            }
        case .chrome:
            if let f = CIFilter(name: "CIPhotoEffectChrome") {
                f.setValue(ci, forKey: kCIInputImageKey)
                if let out = f.outputImage { ci = out }
            }
        case .fade:
            if let f = CIFilter(name: "CIPhotoEffectFade") {
                f.setValue(ci, forKey: kCIInputImageKey)
                if let out = f.outputImage { ci = out }
            }
        case .sepia:
            if let f = CIFilter(name: "CISepiaTone") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(0.85, forKey: kCIInputIntensityKey)
                if let out = f.outputImage { ci = out }
            }
        case .vignette:
            if let f = CIFilter(name: "CIVignette") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(1.4, forKey: kCIInputIntensityKey)
                f.setValue(2.0, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { ci = out }
            }
        }

        // 4. Tone Sliders
        if abs(state.brightness) > 0.005 || abs(state.contrast - 1.0) > 0.005 || abs(state.saturation - 1.0) > 0.005 {
            if let f = CIFilter(name: "CIColorControls") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(state.brightness, forKey: kCIInputBrightnessKey)
                f.setValue(state.contrast, forKey: kCIInputContrastKey)
                f.setValue(state.saturation, forKey: kCIInputSaturationKey)
                if let out = f.outputImage { ci = out }
            }
        }

        // 5. Sharpness
        if state.sharpness > 0.01 {
            if let f = CIFilter(name: "CISharpenLuminance") {
                f.setValue(ci, forKey: kCIInputImageKey)
                f.setValue(state.sharpness, forKey: kCIInputSharpnessKey)
                if let out = f.outputImage { ci = out }
            }
        }

        guard let outCG = ciContext.createCGImage(ci, from: ci.extent) else { return oriented }
        return NSImage(cgImage: outCG, size: NSSize(width: outCG.width, height: outCG.height))
    }

    static func resizeImageIfNeeded(_ image: NSImage, maxDimension: CGFloat?) -> NSImage {
        guard let maxDim = maxDimension, maxDim > 0 else { return image }
        let sz = image.size
        let longest = max(sz.width, sz.height)
        guard longest > maxDim else { return image }
        let scale = maxDim / longest
        let newSize = NSSize(width: round(sz.width * scale), height: round(sz.height * scale))
        return NSImage(size: newSize, flipped: false) { rect in
            NSGraphicsContext.current?.imageInterpolation = .high
            image.draw(in: rect, from: .zero, operation: .copy, fraction: 1.0)
            return true
        }
    }

    static func saveImage(_ image: NSImage, to destURL: URL, jpegQuality: Double = 0.92, maxDimension: CGFloat? = nil) throws {
        let finalImg = resizeImageIfNeeded(image, maxDimension: maxDimension)
        guard let tiffData = finalImg.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiffData) else {
            throw NSError(domain: "MacPhotoView", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode image."])
        }
        let ext = destURL.pathExtension.lowercased()
        let fileType: NSBitmapImageRep.FileType = (ext == "jpg" || ext == "jpeg") ? .jpeg : .png
        let props: [NSBitmapImageRep.PropertyKey: Any] = (fileType == .jpeg) ? [.compressionFactor: jpegQuality] : [:]
        guard let data = rep.representation(using: fileType, properties: props) else {
            throw NSError(domain: "MacPhotoView", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unsupported output format."])
        }
        try data.write(to: destURL, options: .atomic)
    }
}

// MARK: - Live RGB Histogram Widget

final class HistogramView: NSView {
    private var rBins = [CGFloat](repeating: 0, count: 64)
    private var gBins = [CGFloat](repeating: 0, count: 64)
    private var bBins = [CGFloat](repeating: 0, count: 64)
    private var renderToken: Int = 0
    private let workQueue = DispatchQueue(label: "com.macphotoview.histogram", qos: .utility)

    func update(with image: NSImage?) {
        renderToken += 1
        let token = renderToken
        guard let img = image,
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            rBins = [CGFloat](repeating: 0, count: 64)
            gBins = [CGFloat](repeating: 0, count: 64)
            bBins = [CGFloat](repeating: 0, count: 64)
            needsDisplay = true
            return
        }

        workQueue.async { [weak self] in
            let w = 96
            let h = 96
            var pixels = [UInt8](repeating: 0, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: &pixels,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }

            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            var rb = [CGFloat](repeating: 0, count: 64)
            var gb = [CGFloat](repeating: 0, count: 64)
            var bb = [CGFloat](repeating: 0, count: 64)
            var maxCount: CGFloat = 1.0
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let r = Int(pixels[i]) >> 2
                let g = Int(pixels[i + 1]) >> 2
                let b = Int(pixels[i + 2]) >> 2
                rb[r] += 1
                gb[g] += 1
                bb[b] += 1
            }
            for i in 0..<64 {
                maxCount = max(maxCount, rb[i], gb[i], bb[i])
            }
            for i in 0..<64 {
                rb[i] /= maxCount
                gb[i] /= maxCount
                bb[i] /= maxCount
            }
            DispatchQueue.main.async {
                guard let self = self, self.renderToken == token else { return }
                self.rBins = rb
                self.gBins = gb
                self.bBins = bb
                self.needsDisplay = true
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let bg = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        NSColor.black.withAlphaComponent(0.32).setFill()
        bg.fill()
        NSColor.separatorColor.setStroke()
        bg.lineWidth = 1
        bg.stroke()

        let pad: CGFloat = 6
        let drawW = max(1, bounds.width - pad * 2)
        let drawH = max(1, bounds.height - pad * 2)
        let step = drawW / 63.0

        func drawChannel(_ bins: [CGFloat], color: NSColor) {
            let path = NSBezierPath()
            path.move(to: NSPoint(x: pad, y: pad))
            for i in 0..<64 {
                let x = pad + CGFloat(i) * step
                let y = pad + bins[i] * drawH
                path.line(to: NSPoint(x: x, y: y))
            }
            path.line(to: NSPoint(x: pad + drawW, y: pad))
            path.close()
            color.withAlphaComponent(0.35).setFill()
            path.fill()
            color.withAlphaComponent(0.80).setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }

        drawChannel(rBins, color: NSColor.systemRed)
        drawChannel(gBins, color: NSColor.systemGreen)
        drawChannel(bBins, color: NSColor.systemBlue)
    }
}

// MARK: - Interactive Crop Overlay

final class CropOverlayView: NSView {
    enum DragMode {
        case none, move, topLeft, topRight, bottomLeft, bottomRight
    }

    var imageBoundsInView: NSRect = .zero
    var cropRect: NSRect = .zero
    var lockedAspect: CGFloat? = nil
    var sourcePixelSize: NSSize = .zero

    private var dragMode: DragMode = .none
    private var dragStartPoint: NSPoint = .zero
    private var dragStartRect: NSRect = .zero
    private let handleSize: CGFloat = 18.0
    private let minCropDim: CGFloat = 32.0

    func resetCrop(inside imgBounds: NSRect, aspect: CGFloat?) {
        imageBoundsInView = imgBounds
        lockedAspect = aspect
        var rect = imgBounds.insetBy(dx: imgBounds.width * 0.08, dy: imgBounds.height * 0.08)
        if let r = aspect, rect.width > 10, rect.height > 10 {
            rect = fitAspect(r, inside: rect)
        }
        cropRect = rect
        needsDisplay = true
    }

    func setAspect(_ aspect: CGFloat?) {
        lockedAspect = aspect
        guard let r = aspect, imageBoundsInView.width > 10, imageBoundsInView.height > 10 else {
            needsDisplay = true
            return
        }
        cropRect = fitAspect(r, inside: imageBoundsInView.insetBy(dx: imageBoundsInView.width * 0.06, dy: imageBoundsInView.height * 0.06))
        needsDisplay = true
    }

    private func fitAspect(_ ratio: CGFloat, inside bounds: NSRect) -> NSRect {
        let curRatio = bounds.width / max(1.0, bounds.height)
        var w = bounds.width
        var h = bounds.height
        if curRatio > ratio { w = h * ratio } else { h = w / ratio }
        return NSRect(x: bounds.midX - w / 2.0, y: bounds.midY - h / 2.0, width: w, height: h)
    }

    func normalizedCropRect() -> CGRect? {
        guard imageBoundsInView.width > 1, imageBoundsInView.height > 1 else { return nil }
        let nx = max(0.0, min(1.0, (cropRect.minX - imageBoundsInView.minX) / imageBoundsInView.width))
        let ny = max(0.0, min(1.0, (cropRect.minY - imageBoundsInView.minY) / imageBoundsInView.height))
        let nw = max(0.01, min(1.0 - nx, cropRect.width / imageBoundsInView.width))
        let nh = max(0.01, min(1.0 - ny, cropRect.height / imageBoundsInView.height))
        return CGRect(x: nx, y: ny, width: nw, height: nh)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard cropRect.width > 2, cropRect.height > 2 else { return }

        let path = NSBezierPath(rect: bounds)
        path.appendRect(cropRect)
        path.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.58).setFill()
        path.fill()

        NSColor.white.withAlphaComponent(0.35).setStroke()
        let grid = NSBezierPath()
        grid.lineWidth = 1.0
        for i in 1...2 {
            let x = cropRect.minX + cropRect.width * CGFloat(i) / 3.0
            let y = cropRect.minY + cropRect.height * CGFloat(i) / 3.0
            grid.move(to: NSPoint(x: x, y: cropRect.minY))
            grid.line(to: NSPoint(x: x, y: cropRect.maxY))
            grid.move(to: NSPoint(x: cropRect.minX, y: y))
            grid.line(to: NSPoint(x: cropRect.maxX, y: y))
        }
        grid.stroke()

        NSColor.white.setStroke()
        let border = NSBezierPath(rect: cropRect)
        border.lineWidth = 2.0
        border.stroke()

        NSColor.controlAccentColor.setFill()
        let corners = [
            NSPoint(x: cropRect.minX, y: cropRect.maxY),
            NSPoint(x: cropRect.maxX, y: cropRect.maxY),
            NSPoint(x: cropRect.minX, y: cropRect.minY),
            NSPoint(x: cropRect.maxX, y: cropRect.minY)
        ]
        for pt in corners {
            let dot = NSBezierPath(ovalIn: NSRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12))
            dot.fill()
            NSColor.white.setStroke()
            dot.lineWidth = 1.5
            dot.stroke()
        }

        if let norm = normalizedCropRect(), sourcePixelSize.width > 0 {
            let pw = Int(round(norm.width * sourcePixelSize.width))
            let ph = Int(round(norm.height * sourcePixelSize.height))
            let text = " \(pw) × \(ph) px " as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            let sz = text.size(withAttributes: attrs)
            let pillRect = NSRect(
                x: cropRect.midX - sz.width / 2.0 - 6,
                y: min(bounds.maxY - sz.height - 10, cropRect.maxY + 8),
                width: sz.width + 12,
                height: sz.height + 6
            )
            NSColor.black.withAlphaComponent(0.75).setFill()
            NSBezierPath(roundedRect: pillRect, xRadius: 6, yRadius: 6).fill()
            text.draw(at: NSPoint(x: pillRect.minX + 6, y: pillRect.minY + 3), withAttributes: attrs)
        }
    }

    private func hitTestHandle(_ pt: NSPoint) -> DragMode {
        let hs = handleSize
        if hypot(pt.x - cropRect.minX, pt.y - cropRect.maxY) <= hs { return .topLeft }
        if hypot(pt.x - cropRect.maxX, pt.y - cropRect.maxY) <= hs { return .topRight }
        if hypot(pt.x - cropRect.minX, pt.y - cropRect.minY) <= hs { return .bottomLeft }
        if hypot(pt.x - cropRect.maxX, pt.y - cropRect.minY) <= hs { return .bottomRight }
        if cropRect.contains(pt) { return .move }
        return .none
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        dragMode = hitTestHandle(pt)
        dragStartPoint = pt
        dragStartRect = cropRect
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragMode != .none else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let dx = pt.x - dragStartPoint.x
        let dy = pt.y - dragStartPoint.y
        let lim = imageBoundsInView
        var r = dragStartRect

        switch dragMode {
        case .move:
            r.origin.x = max(lim.minX, min(lim.maxX - r.width, dragStartRect.origin.x + dx))
            r.origin.y = max(lim.minY, min(lim.maxY - r.height, dragStartRect.origin.y + dy))
        case .topRight:
            var newW = max(minCropDim, min(lim.maxX - r.minX, dragStartRect.width + dx))
            var newH = max(minCropDim, min(lim.maxY - r.minY, dragStartRect.height + dy))
            if let asp = lockedAspect {
                newH = newW / asp
                if r.minY + newH > lim.maxY { newH = lim.maxY - r.minY; newW = newH * asp }
            }
            r.size = NSSize(width: max(minCropDim, newW), height: max(minCropDim, newH))
        case .topLeft:
            let maxX = dragStartRect.maxX
            var newMinX = max(lim.minX, min(maxX - minCropDim, dragStartRect.minX + dx))
            var newW = maxX - newMinX
            var newH = max(minCropDim, min(lim.maxY - r.minY, dragStartRect.height + dy))
            if let asp = lockedAspect {
                newH = newW / asp
                if r.minY + newH > lim.maxY { newH = lim.maxY - r.minY; newW = newH * asp; newMinX = maxX - newW }
            }
            r = NSRect(x: newMinX, y: dragStartRect.minY, width: newW, height: newH)
        case .bottomRight:
            let maxY = dragStartRect.maxY
            var newW = max(minCropDim, min(lim.maxX - r.minX, dragStartRect.width + dx))
            var newMinY = max(lim.minY, min(maxY - minCropDim, dragStartRect.minY + dy))
            var newH = maxY - newMinY
            if let asp = lockedAspect {
                newH = newW / asp
                if maxY - newH < lim.minY { newH = maxY - lim.minY; newW = newH * asp }
                newMinY = maxY - newH
            }
            r = NSRect(x: dragStartRect.minX, y: newMinY, width: newW, height: newH)
        case .bottomLeft:
            let maxX = dragStartRect.maxX
            let maxY = dragStartRect.maxY
            var newMinX = max(lim.minX, min(maxX - minCropDim, dragStartRect.minX + dx))
            var newW = maxX - newMinX
            var newMinY = max(lim.minY, min(maxY - minCropDim, dragStartRect.minY + dy))
            var newH = maxY - newMinY
            if let asp = lockedAspect {
                newH = newW / asp
                if maxY - newH < lim.minY { newH = maxY - lim.minY; newW = newH * asp; newMinX = maxX - newW }
                newMinY = maxY - newH
            }
            r = NSRect(x: newMinX, y: newMinY, width: newW, height: newH)
        case .none:
            break
        }

        cropRect = r
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        dragMode = .none
    }
}

// MARK: - Supporting Views

final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let docView = documentView else { return rect }
        let docFrame = docView.frame
        if rect.width > docFrame.width { rect.origin.x = (docFrame.width - rect.width) / 2.0 }
        if rect.height > docFrame.height { rect.origin.y = (docFrame.height - rect.height) / 2.0 }
        return rect
    }
}

final class DropContainerView: NSView {
    var onDropURL: ((URL) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              let first = urls.first else {
            return false
        }
        onDropURL?(first)
        return true
    }
}

final class PhotoViewerWindow: NSWindow {
    var onKeyEvent: ((NSEvent) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if let handler = onKeyEvent, handler(event) { return }
        super.keyDown(with: event)
    }
}

// MARK: - Main Application Controller

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: PhotoViewerWindow!
    private var scrollView: NSScrollView!
    private var imageView: NSImageView!
    private var cropOverlay: CropOverlayView!
    private var cropBar: NSView!
    private var compareBadge: NSTextField!
    private var emptyCard: NSView!

    // Right Studio Sidebar
    private var studioPanel: NSView!
    private var studioWidthConstraint: NSLayoutConstraint!
    private var studioTabs: NSSegmentedControl!
    private var editTabContainer: NSView!
    private var infoTabContainer: NSView!
    private var histogramView: HistogramView!
    private var inspectorStack: NSStackView!

    // Edit Controls
    private var filterButtons: [FilterPreset: NSButton] = [:]
    private var autoEnhanceBtn: NSButton!
    private var compareBtn: NSButton!
    private var aspectPopup: NSPopUpButton!
    private var brightnessSlider: NSSlider!
    private var contrastSlider: NSSlider!
    private var saturationSlider: NSSlider!
    private var sharpnessSlider: NSSlider!
    private var brightnessValLbl: NSTextField!
    private var contrastValLbl: NSTextField!
    private var saturationValLbl: NSTextField!
    private var sharpnessValLbl: NSTextField!

    // Filmstrip
    private var filmstripScroll: NSScrollView!
    private var filmstripStack: NSStackView!
    private var filmstripHeightConstraint: NSLayoutConstraint!
    private var thumbButtons: [NSButton] = []
    private var thumbLoadToken: Int = 0
    private var lastHighlightedThumbIndex: Int = -1
    private var photoLoadToken: Int = 0
    private var inspectorLoadToken: Int = 0
    private let photoLoadQueue = DispatchQueue(label: "com.macphotoview.photoload", qos: .userInitiated)
    private let prefetchQueue = DispatchQueue(label: "com.macphotoview.prefetch", qos: .utility)
    private let imageCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 6
        return c
    }()

    // Toolbar Controls
    private var counterLabel: NSTextField!
    private var zoomLabel: NSTextField!
    private var statusLabel: NSTextField!
    private var sortPopup: NSPopUpButton!
    private var slideshowButton: NSButton!
    private var cropButton: NSButton!
    private var editButton: NSButton!
    private var infoButton: NSButton!
    private var themeButton: NSButton!

    // State
    private var currentFolder: URL?
    private var folderImages: [URL] = []
    private var currentIndex: Int = -1
    private var currentOriginalImage: NSImage?
    private var isAnimatedGIF: Bool = false

    private var editState = EditState()
    private var isComparingOriginal: Bool = false
    private var isCropping: Bool = false
    private var fitMode: Bool = true
    private var showStudio: Bool = false
    private var studioTabIndex: Int = 0
    private var showFilmstrip: Bool = true

    private var slideshowTimer: Timer?
    private var slideshowInterval: TimeInterval = 3.0
    private var sortMode: SortMode = .nameAsc
    private var isDarkMode: Bool = true
    private var pendingOpenURL: URL?

    // MARK: - Lifecycle

    private var activationObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadPreferences()
        applyTheme()
        buildMenuBar()
        buildWindow()

        activationObserver = DistributedNotificationCenter.default().addObserver(
            forName: .macPhotoViewActivate,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self else { return }
            if let path = note.userInfo?["path"] as? String,
               FileManager.default.fileExists(atPath: path) {
                self.openURL(URL(fileURLWithPath: path))
            }
            if let win = self.window {
                if win.isMiniaturized { win.deminiaturize(nil) }
                win.makeKeyAndOrderFront(nil)
            }
            NSApp.activate()
        }

        if let pending = pendingOpenURL {
            pendingOpenURL = nil
            openURL(pending)
        } else if CommandLine.arguments.count > 1 {
            let arg = CommandLine.arguments[1]
            if !arg.hasPrefix("-psn_") {
                let argURL = URL(fileURLWithPath: arg)
                if FileManager.default.fileExists(atPath: argURL.path) {
                    openURL(argURL)
                }
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        if window == nil {
            pendingOpenURL = first
        } else {
            openURL(first)
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let win = window {
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { return true }

    func applicationWillTerminate(_ notification: Notification) {
        if let obs = activationObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
            activationObserver = nil
        }
        SingleInstanceManager.shared.release()
    }

    func windowDidResize(_ notification: Notification) {
        if isCropping { cancelCropAction() }
        if fitMode && currentOriginalImage != nil { fitToWindow() }
    }

    // MARK: - Preferences

    private func loadPreferences() {
        let ud = UserDefaults.standard
        if ud.object(forKey: "isDarkMode") != nil { isDarkMode = ud.bool(forKey: "isDarkMode") }
        if let rawSort = ud.string(forKey: "sortMode"), let mode = SortMode(rawValue: rawSort) { sortMode = mode }
        let sec = ud.double(forKey: "slideshowInterval")
        if sec >= 1.0 { slideshowInterval = sec }
        if ud.object(forKey: "showFilmstrip") != nil { showFilmstrip = ud.bool(forKey: "showFilmstrip") }
    }

    private func savePreferences() {
        let ud = UserDefaults.standard
        ud.set(isDarkMode, forKey: "isDarkMode")
        ud.set(sortMode.rawValue, forKey: "sortMode")
        ud.set(slideshowInterval, forKey: "slideshowInterval")
        ud.set(showFilmstrip, forKey: "showFilmstrip")
    }

    private func applyTheme() {
        NSApp.appearance = NSAppearance(named: isDarkMode ? .darkAqua : .aqua)
        if let btn = themeButton { btn.image = symbolImage(isDarkMode ? "sun.max.fill" : "moon.fill") }
    }

    // MARK: - Menu Bar

    private func buildMenuBar() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About MacPhotoView Studio", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit MacPhotoView", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Open Photo...", action: #selector(openPhotoDialog), keyEquivalent: "o")
        let openFolderItem = NSMenuItem(title: "Open Folder...", action: #selector(openFolderDialog), keyEquivalent: "O")
        openFolderItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(openFolderItem)
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Export / Save Edited Copy...", action: #selector(saveEditedCopy), keyEquivalent: "s")
        fileMenu.addItem(withTitle: "Rename Photo...", action: #selector(renameCurrentPhoto), keyEquivalent: "")
        fileMenu.addItem(withTitle: "Reveal in Finder", action: #selector(revealInFinder), keyEquivalent: "r")
        let trashItem = NSMenuItem(title: "Move to Trash", action: #selector(moveToTrashAction), keyEquivalent: "\u{8}")
        trashItem.keyEquivalentModifierMask = [.command]
        fileMenu.addItem(trashItem)
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy Image", action: #selector(copyCurrentImage), keyEquivalent: "c")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Auto-Enhance", action: #selector(toggleAutoEnhanceAction), keyEquivalent: "")
        editMenu.addItem(withTitle: "Compare Before / After", action: #selector(toggleCompareAction), keyEquivalent: "")
        editMenu.addItem(withTitle: "Crop Photo", action: #selector(toggleCropModeAction), keyEquivalent: "")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Rotate Left 90°", action: #selector(rotateLeftAction), keyEquivalent: "[")
        editMenu.addItem(withTitle: "Rotate Right 90°", action: #selector(rotateRightAction), keyEquivalent: "]")
        editMenu.addItem(withTitle: "Flip Horizontal", action: #selector(flipHorizontalAction), keyEquivalent: "h")
        editMenu.addItem(withTitle: "Flip Vertical", action: #selector(flipVerticalAction), keyEquivalent: "v")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Reset All Edits", action: #selector(resetAllEditsAction), keyEquivalent: "")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let navItem = NSMenuItem()
        let navMenu = NSMenu(title: "Navigate")
        navMenu.addItem(withTitle: "Previous Photo", action: #selector(prevPhotoAction), keyEquivalent: "")
        navMenu.addItem(withTitle: "Next Photo", action: #selector(nextPhotoAction), keyEquivalent: "")
        navMenu.addItem(.separator())
        navMenu.addItem(withTitle: "First Photo in Folder", action: #selector(firstPhotoAction), keyEquivalent: "")
        navMenu.addItem(withTitle: "Last Photo in Folder", action: #selector(lastPhotoAction), keyEquivalent: "")
        navItem.submenu = navMenu
        mainMenu.addItem(navItem)

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Zoom In", action: #selector(zoomInAction), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Zoom Out", action: #selector(zoomOutAction), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "Fit to Window", action: #selector(fitToWindowAction), keyEquivalent: "0")
        viewMenu.addItem(withTitle: "Actual Size (100%)", action: #selector(actualSizeAction), keyEquivalent: "1")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Toggle Edit & Filters Studio", action: #selector(toggleEditPanelAction), keyEquivalent: "e")
        viewMenu.addItem(withTitle: "Toggle EXIF & Histogram", action: #selector(toggleInfoPanelAction), keyEquivalent: "i")
        viewMenu.addItem(withTitle: "Toggle Thumbnail Filmstrip", action: #selector(toggleFilmstripAction), keyEquivalent: "b")
        viewMenu.addItem(withTitle: "Toggle Dark / Light Mode", action: #selector(toggleThemeAction), keyEquivalent: "t")
        let fsItem = NSMenuItem(title: "Toggle Fullscreen", action: #selector(toggleFullscreenAction), keyEquivalent: "f")
        fsItem.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(fsItem)
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        let slideItem = NSMenuItem()
        let slideMenu = NSMenu(title: "Slideshow")
        slideMenu.addItem(withTitle: "Play / Pause Slideshow", action: #selector(toggleSlideshowAction), keyEquivalent: "")
        slideMenu.addItem(.separator())
        for sec in [2, 3, 5, 10] {
            let item = NSMenuItem(title: "Interval: \(sec) seconds", action: #selector(setSlideshowIntervalMenu(_:)), keyEquivalent: "")
            item.tag = sec
            slideMenu.addItem(item)
        }
        slideItem.submenu = slideMenu
        mainMenu.addItem(slideItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Window & UI

    private func symbolImage(_ name: String) -> NSImage? {
        return NSImage(systemSymbolName: name, accessibilityDescription: name)
    }

    private func makeButton(title: String = "", symbol: String? = nil, tooltip: String, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.bezelStyle = .rounded
        btn.controlSize = .regular
        btn.toolTip = tooltip
        if let sym = symbol, let img = symbolImage(sym) {
            btn.image = img
            btn.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        }
        return btn
    }

    private func buildWindow() {
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 820)
        window = PhotoViewerWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "MacPhotoView Studio"
        window.minSize = NSSize(width: 940, height: 620)
        window.delegate = self
        window.center()

        window.onKeyEvent = { [weak self] event in self?.handleKeyDown(event) ?? false }

        let root = DropContainerView(frame: frame)
        root.onDropURL = { [weak self] url in self?.openURL(url) }
        window.contentView = root

        // Top Frosted Studio Toolbar
        let topBar = NSVisualEffectView()
        topBar.material = .titlebar
        topBar.blendingMode = .withinWindow
        topBar.state = .active
        topBar.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(topBar)

        let topStack = NSStackView()
        topStack.orientation = .horizontal
        topStack.alignment = .centerY
        topStack.spacing = 6
        topStack.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(topStack)

        let btnOpen = makeButton(title: "Open", symbol: "folder", tooltip: "Open a photo (strictly browses its folder)", action: #selector(openPhotoDialog))
        btnOpen.bezelColor = .controlAccentColor
        let btnPrev = makeButton(symbol: "chevron.left", tooltip: "Previous Photo (←)", action: #selector(prevPhotoAction))
        let btnNext = makeButton(symbol: "chevron.right", tooltip: "Next Photo (→)", action: #selector(nextPhotoAction))

        counterLabel = NSTextField(labelWithString: "0 / 0")
        counterLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        counterLabel.textColor = .secondaryLabelColor

        let btnZoomOut = makeButton(symbol: "minus.magnifyingglass", tooltip: "Zoom Out (-)", action: #selector(zoomOutAction))
        let btnFit = makeButton(title: "Fit", tooltip: "Fit to Window (0 or F)", action: #selector(fitToWindowAction))
        let btnZoomIn = makeButton(symbol: "plus.magnifyingglass", tooltip: "Zoom In (+)", action: #selector(zoomInAction))

        zoomLabel = NSTextField(labelWithString: "100%")
        zoomLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        zoomLabel.textColor = .secondaryLabelColor
        zoomLabel.alignment = .center
        zoomLabel.widthAnchor.constraint(equalToConstant: 44).isActive = true

        let btnRotL = makeButton(symbol: "rotate.left", tooltip: "Rotate Left 90° ([)", action: #selector(rotateLeftAction))
        let btnRotR = makeButton(symbol: "rotate.right", tooltip: "Rotate Right 90° (])", action: #selector(rotateRightAction))
        cropButton = makeButton(title: "Crop", symbol: "crop", tooltip: "Crop Photo (C)", action: #selector(toggleCropModeAction))
        editButton = makeButton(title: "Studio", symbol: "slider.horizontal.3", tooltip: "Edit, Filters & Auto-Enhance (E)", action: #selector(toggleEditPanelAction))
        slideshowButton = makeButton(title: "Play", symbol: "play.fill", tooltip: "Play / Pause Slideshow (Space)", action: #selector(toggleSlideshowAction))

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        sortPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for mode in SortMode.allCases { sortPopup.addItem(withTitle: mode.title) }
        if let idx = SortMode.allCases.firstIndex(of: sortMode) { sortPopup.selectItem(at: idx) }
        sortPopup.target = self
        sortPopup.action = #selector(sortChangedAction)

        infoButton = makeButton(symbol: "info.circle", tooltip: "EXIF & RGB Histogram (I)", action: #selector(toggleInfoPanelAction))
        let btnFull = makeButton(symbol: "arrow.up.left.and.arrow.down.right", tooltip: "Fullscreen (⌃⌘F)", action: #selector(toggleFullscreenAction))
        let btnTrash = makeButton(symbol: "trash", tooltip: "Move to Trash (Delete)", action: #selector(moveToTrashAction))
        themeButton = makeButton(symbol: isDarkMode ? "sun.max.fill" : "moon.fill", tooltip: "Toggle Dark / Light Mode (⌘T)", action: #selector(toggleThemeAction))

        for v in [btnOpen, btnPrev, btnNext, counterLabel!, btnZoomOut, btnFit, btnZoomIn, zoomLabel!, btnRotL, btnRotR, cropButton!, editButton!, slideshowButton!, spacer, sortPopup!, infoButton!, btnFull, btnTrash, themeButton!] {
            topStack.addArrangedSubview(v)
        }

        // Middle Stage
        let middleArea = NSView()
        middleArea.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(middleArea)

        scrollView = NSScrollView()
        scrollView.contentView = CenteringClipView()
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(calibratedWhite: 0.055, alpha: 1.0)
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.05
        scrollView.maxMagnification = 20.0
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.animates = true
        scrollView.documentView = imageView
        middleArea.addSubview(scrollView)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(scrollViewDidMagnify),
            name: NSScrollView.didEndLiveMagnifyNotification,
            object: scrollView
        )

        // Interactive Crop Overlay + Floating Crop Bar
        cropOverlay = CropOverlayView()
        cropOverlay.isHidden = true
        cropOverlay.translatesAutoresizingMaskIntoConstraints = false
        middleArea.addSubview(cropOverlay)

        cropBar = buildFloatingCropBar()
        cropBar.isHidden = true
        cropBar.translatesAutoresizingMaskIntoConstraints = false
        middleArea.addSubview(cropBar)

        // Before/After Compare Floating Pill
        compareBadge = NSTextField(labelWithString: "  ORIGINAL (Before) — Press \\ to return  ")
        compareBadge.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        compareBadge.textColor = .white
        compareBadge.drawsBackground = true
        compareBadge.backgroundColor = NSColor.black.withAlphaComponent(0.76)
        compareBadge.wantsLayer = true
        compareBadge.layer?.cornerRadius = 8
        compareBadge.layer?.masksToBounds = true
        compareBadge.isHidden = true
        compareBadge.translatesAutoresizingMaskIntoConstraints = false
        middleArea.addSubview(compareBadge)

        // Welcome Studio Hero Card
        emptyCard = buildEmptyCard()
        emptyCard.translatesAutoresizingMaskIntoConstraints = false
        middleArea.addSubview(emptyCard)

        // Right Studio Sidebar
        studioPanel = buildStudioPanel()
        studioPanel.translatesAutoresizingMaskIntoConstraints = false
        middleArea.addSubview(studioPanel)
        studioWidthConstraint = studioPanel.widthAnchor.constraint(equalToConstant: 0)

        // Bottom Filmstrip
        filmstripScroll = NSScrollView()
        filmstripScroll.hasHorizontalScroller = true
        filmstripScroll.hasVerticalScroller = false
        filmstripScroll.autohidesScrollers = true
        filmstripScroll.drawsBackground = true
        filmstripScroll.backgroundColor = .windowBackgroundColor
        filmstripScroll.translatesAutoresizingMaskIntoConstraints = false

        filmstripStack = NSStackView()
        filmstripStack.orientation = .horizontal
        filmstripStack.alignment = .centerY
        filmstripStack.spacing = 8
        filmstripStack.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        filmstripStack.translatesAutoresizingMaskIntoConstraints = false
        filmstripScroll.documentView = filmstripStack
        NSLayoutConstraint.activate([
            filmstripStack.leadingAnchor.constraint(equalTo: filmstripScroll.contentView.leadingAnchor),
            filmstripStack.topAnchor.constraint(equalTo: filmstripScroll.contentView.topAnchor),
            filmstripStack.bottomAnchor.constraint(equalTo: filmstripScroll.contentView.bottomAnchor)
        ])
        root.addSubview(filmstripScroll)
        filmstripHeightConstraint = filmstripScroll.heightAnchor.constraint(equalToConstant: showFilmstrip ? 94 : 0)

        // Bottom Status Bar
        let statusBar = NSView()
        statusBar.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(statusBar)

        statusLabel = NSTextField(labelWithString: "Ready — Open any photo or folder to browse strictly inside that folder.")
        statusLabel.font = NSFont.systemFont(ofSize: 11.5)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingMiddle
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusBar.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: root.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 46),

            topStack.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 12),
            topStack.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -12),
            topStack.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            middleArea.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            middleArea.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            middleArea.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            middleArea.bottomAnchor.constraint(equalTo: filmstripScroll.topAnchor),

            scrollView.topAnchor.constraint(equalTo: middleArea.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: middleArea.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: studioPanel.leadingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: middleArea.bottomAnchor),

            cropOverlay.topAnchor.constraint(equalTo: scrollView.topAnchor),
            cropOverlay.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            cropOverlay.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            cropOverlay.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),

            cropBar.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            cropBar.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -16),

            compareBadge.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            compareBadge.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 14),
            compareBadge.heightAnchor.constraint(equalToConstant: 26),

            emptyCard.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyCard.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            emptyCard.widthAnchor.constraint(equalToConstant: 540),

            studioPanel.topAnchor.constraint(equalTo: middleArea.topAnchor),
            studioPanel.trailingAnchor.constraint(equalTo: middleArea.trailingAnchor),
            studioPanel.bottomAnchor.constraint(equalTo: middleArea.bottomAnchor),
            studioWidthConstraint,

            filmstripScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            filmstripScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            filmstripScroll.bottomAnchor.constraint(equalTo: statusBar.topAnchor),
            filmstripHeightConstraint,

            statusBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            statusBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            statusBar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            statusBar.heightAnchor.constraint(equalToConstant: 26),

            statusLabel.leadingAnchor.constraint(equalTo: statusBar.leadingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(equalTo: statusBar.trailingAnchor, constant: -12),
            statusLabel.centerYAnchor.constraint(equalTo: statusBar.centerYAnchor)
        ])

        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func buildFloatingCropBar() -> NSView {
        let pill = NSVisualEffectView()
        pill.material = .hudWindow
        pill.blendingMode = .withinWindow
        pill.state = .active
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 12
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        row.translatesAutoresizingMaskIntoConstraints = false

        let lbl = NSTextField(labelWithString: "Aspect:")
        lbl.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        lbl.textColor = .secondaryLabelColor

        aspectPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for asp in CropAspect.allCases { aspectPopup.addItem(withTitle: asp.rawValue) }
        aspectPopup.target = self
        aspectPopup.action = #selector(cropAspectChangedAction)

        let btnCancel = makeButton(title: "Cancel", tooltip: "Cancel Crop (Esc)", action: #selector(cancelCropAction))
        let btnApply = makeButton(title: "Apply Crop", symbol: "checkmark", tooltip: "Apply Crop (Return)", action: #selector(applyCropAction))
        btnApply.bezelColor = .controlAccentColor

        for v in [lbl, aspectPopup!, btnCancel, btnApply] { row.addArrangedSubview(v) }
        pill.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: pill.topAnchor),
            row.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor)
        ])
        return pill
    }

    private func buildEmptyCard() -> NSView {
        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 18
        box.borderWidth = 1
        box.borderColor = .separatorColor
        box.fillColor = .windowBackgroundColor
        box.contentViewMargins = NSSize(width: 0, height: 0)

        let outer = NSStackView()
        outer.orientation = .vertical
        outer.alignment = .centerX
        outer.spacing = 0
        outer.translatesAutoresizingMaskIntoConstraints = false

        // High-res bundled Studio Hero artwork header
        if let heroURL = ImageUtils.bundledAssetURL(named: "studio_hero.png"),
           let heroImg = NSImage(contentsOf: heroURL) {
            let heroView = NSImageView(image: heroImg)
            heroView.imageScaling = .scaleAxesIndependently
            heroView.wantsLayer = true
            heroView.layer?.cornerRadius = 16
            heroView.layer?.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            heroView.layer?.masksToBounds = true
            heroView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                heroView.widthAnchor.constraint(equalToConstant: 540),
                heroView.heightAnchor.constraint(equalToConstant: 195)
            ])
            outer.addArrangedSubview(heroView)
        }

        let body = NSStackView()
        body.orientation = .vertical
        body.alignment = .centerX
        body.spacing = 12
        body.edgeInsets = NSEdgeInsets(top: 22, left: 28, bottom: 26, right: 28)

        let title = NSTextField(labelWithString: "MacPhotoView Studio")
        title.font = NSFont.systemFont(ofSize: 22, weight: .bold)

        let desc = NSTextField(wrappingLabelWithString: "Fast, strictly single-folder macOS photo viewer with Interactive Crop, 12 GPU Filters, Auto-Enhance, Live RGB Histogram, and EXIF Inspector. Drop any image or folder here.")
        desc.alignment = .center
        desc.textColor = .secondaryLabelColor
        desc.font = NSFont.systemFont(ofSize: 13)
        desc.preferredMaxLayoutWidth = 460

        let btnRow = NSStackView()
        btnRow.orientation = .horizontal
        btnRow.spacing = 10
        let bPhoto = makeButton(title: "Open Photo", symbol: "photo", tooltip: "Choose an image", action: #selector(openPhotoDialog))
        bPhoto.bezelColor = .controlAccentColor
        let bFolder = makeButton(title: "Open Folder", symbol: "folder", tooltip: "Choose a folder", action: #selector(openFolderDialog))
        btnRow.addArrangedSubview(bPhoto)
        btnRow.addArrangedSubview(bFolder)

        body.addArrangedSubview(title)
        body.addArrangedSubview(desc)
        body.addArrangedSubview(btnRow)
        outer.addArrangedSubview(body)

        box.contentView?.addSubview(outer)
        if let cv = box.contentView {
            NSLayoutConstraint.activate([
                outer.topAnchor.constraint(equalTo: cv.topAnchor),
                outer.bottomAnchor.constraint(equalTo: cv.bottomAnchor),
                outer.leadingAnchor.constraint(equalTo: cv.leadingAnchor),
                outer.trailingAnchor.constraint(equalTo: cv.trailingAnchor)
            ])
        }
        return box
    }

    private func buildStudioPanel() -> NSView {
        let container = NSVisualEffectView()
        container.material = .sidebar
        container.blendingMode = .withinWindow
        container.state = .active

        studioTabs = NSSegmentedControl(labels: ["Edit & Filters", "Info & Histogram"], trackingMode: .selectOne, target: self, action: #selector(studioTabChanged))
        studioTabs.selectedSegment = 0
        studioTabs.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(studioTabs)

        editTabContainer = buildEditTab()
        editTabContainer.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(editTabContainer)

        infoTabContainer = buildInfoTab()
        infoTabContainer.isHidden = true
        infoTabContainer.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(infoTabContainer)

        NSLayoutConstraint.activate([
            studioTabs.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            studioTabs.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            studioTabs.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),

            editTabContainer.topAnchor.constraint(equalTo: studioTabs.bottomAnchor, constant: 10),
            editTabContainer.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            editTabContainer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            editTabContainer.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            infoTabContainer.topAnchor.constraint(equalTo: studioTabs.bottomAnchor, constant: 10),
            infoTabContainer.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            infoTabContainer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            infoTabContainer.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    private func makeSliderRow(title: String, minVal: Double, maxVal: Double, initVal: Double, action: Selector) -> (NSView, NSSlider, NSTextField) {
        let wrap = NSStackView()
        wrap.orientation = .vertical
        wrap.alignment = .leading
        wrap.spacing = 3

        let top = NSStackView()
        top.orientation = .horizontal
        let kLbl = NSTextField(labelWithString: title)
        kLbl.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        kLbl.textColor = .secondaryLabelColor
        let sp = NSView()
        sp.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let vLbl = NSTextField(labelWithString: String(format: "%.2f", initVal))
        vLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        vLbl.textColor = .secondaryLabelColor
        top.addArrangedSubview(kLbl)
        top.addArrangedSubview(sp)
        top.addArrangedSubview(vLbl)

        let slider = NSSlider(value: initVal, minValue: minVal, maxValue: maxVal, target: self, action: action)
        slider.isContinuous = true

        wrap.addArrangedSubview(top)
        wrap.addArrangedSubview(slider)
        top.widthAnchor.constraint(equalTo: wrap.widthAnchor).isActive = true
        slider.widthAnchor.constraint(equalTo: wrap.widthAnchor).isActive = true
        return (wrap, slider, vLbl)
    }

    private func buildEditTab() -> NSView {
        let host = NSView()

        let sv = NSScrollView()
        sv.drawsBackground = false
        sv.hasVerticalScroller = true
        sv.autohidesScrollers = true
        sv.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 14, bottom: 14, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        sv.documentView = stack
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: sv.contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: sv.contentView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: sv.contentView.topAnchor)
        ])
        host.addSubview(sv)

        // 1. Quick Studio Tools (Auto-Enhance + Compare + Crop + Flips)
        let quickHdr = NSTextField(labelWithString: "QUICK TOOLS")
        quickHdr.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        quickHdr.textColor = .secondaryLabelColor
        stack.addArrangedSubview(quickHdr)

        let magicRow = NSStackView()
        magicRow.orientation = .horizontal
        magicRow.distribution = .fillEqually
        magicRow.spacing = 6
        autoEnhanceBtn = makeButton(title: "Auto Enhance", symbol: "wand.and.stars", tooltip: "Apple CoreImage Auto-Enhance (A)", action: #selector(toggleAutoEnhanceAction))
        compareBtn = makeButton(title: "Compare", symbol: "eye", tooltip: "Before / After Compare (\\)", action: #selector(toggleCompareAction))
        magicRow.addArrangedSubview(autoEnhanceBtn)
        magicRow.addArrangedSubview(compareBtn)
        stack.addArrangedSubview(magicRow)
        magicRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true

        let cropRow = NSStackView()
        cropRow.orientation = .horizontal
        cropRow.distribution = .fillEqually
        cropRow.spacing = 6
        let bCrop = makeButton(title: "Crop", symbol: "crop", tooltip: "Interactive Crop (C)", action: #selector(toggleCropModeAction))
        let bFlipH = makeButton(title: "Flip H", tooltip: "Flip Horizontal (H)", action: #selector(flipHorizontalAction))
        let bFlipV = makeButton(title: "Flip V", tooltip: "Flip Vertical (V)", action: #selector(flipVerticalAction))
        for b in [bCrop, bFlipH, bFlipV] { cropRow.addArrangedSubview(b) }
        stack.addArrangedSubview(cropRow)
        cropRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true

        // 2. 12 Photo Filters Grid
        let fltHdr = NSTextField(labelWithString: "PHOTO FILTERS (12)")
        fltHdr.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        fltHdr.textColor = .secondaryLabelColor
        stack.addArrangedSubview(fltHdr)

        let presets = FilterPreset.allCases
        for rowIdx in stride(from: 0, to: presets.count, by: 2) {
            let row = NSStackView()
            row.orientation = .horizontal
            row.distribution = .fillEqually
            row.spacing = 6
            for col in 0..<2 where rowIdx + col < presets.count {
                let preset = presets[rowIdx + col]
                let btn = NSButton(title: preset.rawValue, target: self, action: #selector(filterPresetClicked(_:)))
                btn.bezelStyle = .rounded
                btn.tag = rowIdx + col
                filterButtons[preset] = btn
                row.addArrangedSubview(btn)
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        }

        // 3. Tone Sliders
        let toneHdr = NSTextField(labelWithString: "TONE ADJUSTMENTS")
        toneHdr.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        toneHdr.textColor = .secondaryLabelColor
        stack.addArrangedSubview(toneHdr)

        let (bRow, bSld, bLbl) = makeSliderRow(title: "Brightness", minVal: -0.30, maxVal: 0.30, initVal: 0.0, action: #selector(toneSliderChanged))
        brightnessSlider = bSld; brightnessValLbl = bLbl
        let (cRow, cSld, cLbl) = makeSliderRow(title: "Contrast", minVal: 0.50, maxVal: 1.80, initVal: 1.0, action: #selector(toneSliderChanged))
        contrastSlider = cSld; contrastValLbl = cLbl
        let (sRow, sSld, sLbl) = makeSliderRow(title: "Saturation", minVal: 0.0, maxVal: 2.0, initVal: 1.0, action: #selector(toneSliderChanged))
        saturationSlider = sSld; saturationValLbl = sLbl
        let (shRow, shSld, shLbl) = makeSliderRow(title: "Sharpness", minVal: 0.0, maxVal: 1.5, initVal: 0.0, action: #selector(toneSliderChanged))
        sharpnessSlider = shSld; sharpnessValLbl = shLbl

        for r in [bRow, cRow, sRow, shRow] {
            stack.addArrangedSubview(r)
            r.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        }

        // Footer
        let footer = NSStackView()
        footer.orientation = .horizontal
        footer.distribution = .fillEqually
        footer.spacing = 8
        footer.translatesAutoresizingMaskIntoConstraints = false

        let btnReset = makeButton(title: "Reset", symbol: "arrow.counterclockwise", tooltip: "Reset all edits", action: #selector(resetAllEditsAction))
        let btnSave = makeButton(title: "Export Copy", symbol: "square.and.arrow.down", tooltip: "Export edited copy (⌘S)", action: #selector(saveEditedCopy))
        btnSave.bezelColor = .controlAccentColor
        footer.addArrangedSubview(btnReset)
        footer.addArrangedSubview(btnSave)
        host.addSubview(footer)

        NSLayoutConstraint.activate([
            sv.topAnchor.constraint(equalTo: host.topAnchor),
            sv.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            sv.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            sv.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -10),

            footer.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 12),
            footer.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -12),
            footer.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -12)
        ])

        updateFilterButtonStyles()
        return host
    }

    private func buildInfoTab() -> NSView {
        let host = NSView()

        let histTitle = NSTextField(labelWithString: "RGB HISTOGRAM")
        histTitle.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        histTitle.textColor = .secondaryLabelColor
        histTitle.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(histTitle)

        histogramView = HistogramView()
        histogramView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(histogramView)

        let sv = NSScrollView()
        sv.drawsBackground = false
        sv.hasVerticalScroller = true
        sv.autohidesScrollers = true
        sv.translatesAutoresizingMaskIntoConstraints = false

        inspectorStack = NSStackView()
        inspectorStack.orientation = .vertical
        inspectorStack.alignment = .leading
        inspectorStack.spacing = 8
        inspectorStack.edgeInsets = NSEdgeInsets(top: 6, left: 14, bottom: 14, right: 14)
        inspectorStack.translatesAutoresizingMaskIntoConstraints = false
        sv.documentView = inspectorStack
        NSLayoutConstraint.activate([
            inspectorStack.leadingAnchor.constraint(equalTo: sv.contentView.leadingAnchor),
            inspectorStack.trailingAnchor.constraint(equalTo: sv.contentView.trailingAnchor),
            inspectorStack.topAnchor.constraint(equalTo: sv.contentView.topAnchor)
        ])
        host.addSubview(sv)

        NSLayoutConstraint.activate([
            histTitle.topAnchor.constraint(equalTo: host.topAnchor, constant: 4),
            histTitle.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 14),

            histogramView.topAnchor.constraint(equalTo: histTitle.bottomAnchor, constant: 6),
            histogramView.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 14),
            histogramView.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -14),
            histogramView.heightAnchor.constraint(equalToConstant: 88),

            sv.topAnchor.constraint(equalTo: histogramView.bottomAnchor, constant: 10),
            sv.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            sv.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            sv.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
        return host
    }

    // MARK: - Folder-Scoped Loading & Navigation

    @objc private func openPhotoDialog() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType.image]
        if let dir = currentFolder { panel.directoryURL = dir }
        if panel.runModal() == .OK, let url = panel.url { openURL(url) }
    }

    @objc private func openFolderDialog() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if let dir = currentFolder { panel.directoryURL = dir }
        if panel.runModal() == .OK, let url = panel.url { openURL(url) }
    }

    private func openURL(_ url: URL) {
        let resolved = url.standardizedFileURL
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDir) else { return }

        let folder: URL
        let selectedFile: URL?
        if isDir.boolValue {
            folder = resolved
            selectedFile = nil
        } else if ImageUtils.isSupportedImage(resolved) {
            folder = resolved.deletingLastPathComponent()
            selectedFile = resolved
        } else {
            statusLabel.stringValue = "Unsupported file: \(resolved.lastPathComponent)"
            return
        }

        stopSlideshow()
        cancelCropAction()
        imageCache.removeAllObjects()
        photoLoadToken += 1
        inspectorLoadToken += 1
        lastHighlightedThumbIndex = -1
        currentFolder = folder
        folderImages = ImageUtils.scanFolder(folder, sortMode: sortMode)

        if folderImages.isEmpty {
            currentIndex = -1
            currentOriginalImage = nil
            imageView.image = nil
            histogramView.update(with: nil)
            emptyCard.isHidden = false
            counterLabel.stringValue = "0 / 0"
            clearFilmstrip()
            statusLabel.stringValue = "No supported images directly inside: \(folder.lastPathComponent)"
            return
        }

        rebuildFilmstrip()
        let startIdx = selectedFile.flatMap { folderImages.firstIndex(of: $0) } ?? 0
        showPhoto(at: startIdx)
    }

    private func showPhoto(at index: Int) {
        guard !folderImages.isEmpty else { return }
        cancelCropAction()
        isComparingOriginal = false
        compareBadge.isHidden = true

        let safeIdx = max(0, min(index, folderImages.count - 1))
        currentIndex = safeIdx
        let url = folderImages[safeIdx]

        editState = EditState()
        syncEditControlsToState()
        fitMode = true

        photoLoadToken += 1
        let token = photoLoadToken

        // Update lightweight chrome immediately so rapid Next/Prev never feels stuck
        highlightThumbnail(at: safeIdx)
        counterLabel.stringValue = "\(safeIdx + 1) / \(folderImages.count)"
        window.title = "\(url.lastPathComponent) — \(currentFolder?.lastPathComponent ?? "MacPhotoView Studio")"

        let cacheKey = url.path as NSString
        if let cached = imageCache.object(forKey: cacheKey) {
            applyLoadedPhoto(cached, url: url, index: safeIdx)
            prefetchNeighbors(around: safeIdx, token: token)
            return
        }

        statusLabel.stringValue = "Loading \(url.lastPathComponent)…"
        photoLoadQueue.async { [weak self] in
            let loaded = ImageUtils.loadDisplayImage(for: url)
            DispatchQueue.main.async {
                guard let self = self, self.photoLoadToken == token else { return }
                guard let img = loaded else {
                    self.statusLabel.stringValue = "Could not open image: \(url.lastPathComponent)"
                    return
                }
                self.imageCache.setObject(img, forKey: cacheKey)
                self.applyLoadedPhoto(img, url: url, index: safeIdx)
                self.prefetchNeighbors(around: safeIdx, token: token)
            }
        }
    }

    private func applyLoadedPhoto(_ img: NSImage, url: URL, index: Int) {
        currentOriginalImage = img
        isAnimatedGIF = (url.pathExtension.lowercased() == "gif")
        emptyCard.isHidden = true
        renderCurrentImage(refit: true)
        if showStudio && studioTabIndex == 1 {
            updateInspector(for: url)
        }
    }

    private func prefetchNeighbors(around index: Int, token: Int) {
        let count = folderImages.count
        guard count > 1 else { return }
        var targets: [URL] = []
        let nextIdx = (index + 1) % count
        let prevIdx = (index - 1 + count) % count
        targets.append(folderImages[nextIdx])
        if prevIdx != nextIdx { targets.append(folderImages[prevIdx]) }

        for targetURL in targets {
            let key = targetURL.path as NSString
            if imageCache.object(forKey: key) != nil { continue }
            prefetchQueue.async { [weak self] in
                guard let self = self, self.photoLoadToken == token else { return }
                if let img = ImageUtils.loadDisplayImage(for: targetURL) {
                    self.imageCache.setObject(img, forKey: key)
                }
            }
        }
    }

    private func updateStatusLine(url: URL, displayed: NSImage) {
        let pxSize = displayed.size
        var extras: [String] = []
        if editState.autoEnhance { extras.append("Auto-Enhanced") }
        if editState.filter != .original { extras.append("Filter: \(editState.filter.rawValue)") }
        if editState.normalizedCrop != nil { extras.append("Cropped") }
        let suffix = extras.isEmpty ? "" : "  •  " + extras.joined(separator: ", ")
        statusLabel.stringValue = "Folder: \(url.deletingLastPathComponent().lastPathComponent)  •  \(url.lastPathComponent)  •  \(Int(pxSize.width)) × \(Int(pxSize.height))  •  \(ImageUtils.formatBytes(ImageUtils.fileSize(url)))\(suffix)"
    }

    private func renderCurrentImage(refit: Bool) {
        guard let orig = currentOriginalImage else { return }
        let displayImg: NSImage
        if isComparingOriginal || editState.isDefault {
            displayImg = orig
        } else {
            displayImg = ImageUtils.processImage(orig, state: editState)
        }

        imageView.image = displayImg
        imageView.frame = NSRect(origin: .zero, size: displayImg.size)

        if showStudio && studioTabIndex == 1 {
            histogramView.update(with: displayImg)
        }

        if refit || fitMode { fitToWindow() } else { updateZoomLabel() }

        if currentIndex >= 0 && currentIndex < folderImages.count {
            updateStatusLine(url: folderImages[currentIndex], displayed: displayImg)
        }
    }

    private func fitToWindow() {
        guard let img = imageView.image, img.size.width > 0, img.size.height > 0 else { return }
        fitMode = true
        let avail = scrollView.contentView.bounds.size
        guard avail.width > 20, avail.height > 20 else { return }
        let targetScale = min(avail.width / img.size.width, avail.height / img.size.height, 1.0)
        scrollView.magnification = max(scrollView.minMagnification, min(targetScale, scrollView.maxMagnification))
        updateZoomLabel()
    }

    private func updateZoomLabel() {
        zoomLabel.stringValue = "\(max(1, Int(round(scrollView.magnification * 100.0))))%"
    }

    @objc private func scrollViewDidMagnify() {
        fitMode = false
        updateZoomLabel()
    }

    // MARK: - Crop Mode

    @objc private func toggleCropModeAction() {
        if isCropping { cancelCropAction(); return }
        guard currentOriginalImage != nil else { return }
        stopSlideshow()
        isComparingOriginal = false
        compareBadge.isHidden = true
        isCropping = true
        fitToWindow()

        DispatchQueue.main.async {
            guard self.isCropping, let img = self.imageView.image else { return }
            let imgRectInOverlay = self.cropOverlay.convert(self.imageView.bounds, from: self.imageView)
                .intersection(self.cropOverlay.bounds)
            guard imgRectInOverlay.width > 20, imgRectInOverlay.height > 20 else {
                self.isCropping = false
                return
            }
            self.cropOverlay.sourcePixelSize = img.size
            let aspIdx = self.aspectPopup.indexOfSelectedItem
            let asp = (aspIdx >= 0 && aspIdx < CropAspect.allCases.count) ? CropAspect.allCases[aspIdx].ratio : nil
            self.cropOverlay.resetCrop(inside: imgRectInOverlay, aspect: asp)
            self.cropOverlay.isHidden = false
            self.cropBar.isHidden = false
            self.cropButton.bezelColor = .controlAccentColor
            self.statusLabel.stringValue = "Crop Mode: Drag corners or move box, then click Apply Crop (Return) or Cancel (Esc)."
        }
    }

    @objc private func cropAspectChangedAction() {
        let idx = aspectPopup.indexOfSelectedItem
        guard idx >= 0 && idx < CropAspect.allCases.count else { return }
        cropOverlay.setAspect(CropAspect.allCases[idx].ratio)
    }

    @objc private func applyCropAction() {
        guard isCropping, let newNorm = cropOverlay.normalizedCropRect() else { return }
        if let existing = editState.normalizedCrop {
            editState.normalizedCrop = CGRect(
                x: existing.origin.x + newNorm.origin.x * existing.width,
                y: existing.origin.y + newNorm.origin.y * existing.height,
                width: newNorm.width * existing.width,
                height: newNorm.height * existing.height
            )
        } else {
            editState.normalizedCrop = newNorm
        }
        cancelCropAction()
        renderCurrentImage(refit: true)
    }

    @objc private func cancelCropAction() {
        isCropping = false
        cropOverlay?.isHidden = true
        cropBar?.isHidden = true
        cropButton?.bezelColor = nil
    }

    // MARK: - Auto-Enhance, Compare, Filters & Tone Controls

    @objc private func toggleAutoEnhanceAction() {
        guard currentOriginalImage != nil else { return }
        editState.autoEnhance.toggle()
        isComparingOriginal = false
        compareBadge.isHidden = true
        updateFilterButtonStyles()
        renderCurrentImage(refit: false)
    }

    @objc private func toggleCompareAction() {
        guard currentOriginalImage != nil, !editState.isDefault else { return }
        isComparingOriginal.toggle()
        compareBadge.isHidden = !isComparingOriginal
        compareBtn?.bezelColor = isComparingOriginal ? .controlAccentColor : nil
        renderCurrentImage(refit: false)
    }

    @objc private func filterPresetClicked(_ sender: NSButton) {
        let presets = FilterPreset.allCases
        guard sender.tag >= 0 && sender.tag < presets.count else { return }
        editState.filter = presets[sender.tag]
        isComparingOriginal = false
        compareBadge.isHidden = true
        updateFilterButtonStyles()
        renderCurrentImage(refit: false)
    }

    @objc private func toneSliderChanged() {
        editState.brightness = brightnessSlider.doubleValue
        editState.contrast = contrastSlider.doubleValue
        editState.saturation = saturationSlider.doubleValue
        editState.sharpness = sharpnessSlider.doubleValue
        isComparingOriginal = false
        compareBadge.isHidden = true
        updateSliderReadouts()
        renderCurrentImage(refit: false)
    }

    @objc private func resetAllEditsAction() {
        cancelCropAction()
        isComparingOriginal = false
        compareBadge.isHidden = true
        editState = EditState()
        syncEditControlsToState()
        renderCurrentImage(refit: true)
    }

    private func syncEditControlsToState() {
        brightnessSlider?.doubleValue = editState.brightness
        contrastSlider?.doubleValue = editState.contrast
        saturationSlider?.doubleValue = editState.saturation
        sharpnessSlider?.doubleValue = editState.sharpness
        updateSliderReadouts()
        updateFilterButtonStyles()
    }

    private func updateSliderReadouts() {
        brightnessValLbl?.stringValue = String(format: "%+.2f", editState.brightness)
        contrastValLbl?.stringValue = String(format: "%.2f", editState.contrast)
        saturationValLbl?.stringValue = String(format: "%.2f", editState.saturation)
        sharpnessValLbl?.stringValue = String(format: "%.2f", editState.sharpness)
    }

    private func updateFilterButtonStyles() {
        for (preset, btn) in filterButtons {
            btn.bezelColor = (preset == editState.filter) ? .controlAccentColor : nil
        }
        autoEnhanceBtn?.bezelColor = editState.autoEnhance ? .controlAccentColor : nil
        compareBtn?.bezelColor = isComparingOriginal ? .controlAccentColor : nil
    }

    // MARK: - Studio Sidebar Tabs

    private func setStudioOpen(_ open: Bool, tab: Int? = nil) {
        if let t = tab {
            studioTabIndex = t
            studioTabs.selectedSegment = t
            editTabContainer.isHidden = (t != 0)
            infoTabContainer.isHidden = (t != 1)
        }
        showStudio = open
        studioWidthConstraint.constant = open ? 300 : 0
        if open && studioTabIndex == 1 {
            if let disp = imageView.image {
                histogramView.update(with: disp)
            }
            if currentIndex >= 0 && currentIndex < folderImages.count {
                updateInspector(for: folderImages[currentIndex])
            }
        }
        if fitMode && currentOriginalImage != nil && !isCropping {
            DispatchQueue.main.async { [weak self] in self?.fitToWindow() }
        }
    }

    @objc private func studioTabChanged() { setStudioOpen(true, tab: studioTabs.selectedSegment) }

    @objc private func toggleEditPanelAction() {
        if showStudio && studioTabIndex == 0 { setStudioOpen(false) } else { setStudioOpen(true, tab: 0) }
    }

    @objc private func toggleInfoPanelAction() {
        if showStudio && studioTabIndex == 1 { setStudioOpen(false) } else { setStudioOpen(true, tab: 1) }
    }

    // MARK: - Filmstrip

    private func clearFilmstrip() {
        thumbLoadToken += 1
        for v in filmstripStack.arrangedSubviews {
            filmstripStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        thumbButtons.removeAll()
        lastHighlightedThumbIndex = -1
    }

    private func rebuildFilmstrip() {
        clearFilmstrip()
        thumbLoadToken += 1
        let token = thumbLoadToken
        let snapshot = folderImages

        for (idx, url) in snapshot.enumerated() {
            let btn = NSButton()
            btn.bezelStyle = .regularSquare
            btn.isBordered = true
            btn.imageScaling = .scaleProportionallyUpOrDown
            btn.title = ""
            btn.toolTip = url.lastPathComponent
            btn.tag = idx
            btn.target = self
            btn.action = #selector(thumbnailClicked(_:))
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 6
            btn.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                btn.widthAnchor.constraint(equalToConstant: 78),
                btn.heightAnchor.constraint(equalToConstant: 66)
            ])
            filmstripStack.addArrangedSubview(btn)
            thumbButtons.append(btn)
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for (idx, url) in snapshot.enumerated() {
                guard let self = self, self.thumbLoadToken == token else { return }
                if let thumb = ImageUtils.makeThumbnail(for: url, maxPixel: 150) {
                    DispatchQueue.main.async {
                        guard self.thumbLoadToken == token, idx < self.thumbButtons.count else { return }
                        self.thumbButtons[idx].image = thumb
                    }
                }
            }
        }
    }

    private func highlightThumbnail(at index: Int) {
        if lastHighlightedThumbIndex >= 0 && lastHighlightedThumbIndex < thumbButtons.count {
            let prevBtn = thumbButtons[lastHighlightedThumbIndex]
            prevBtn.layer?.borderWidth = 0.0
            prevBtn.layer?.borderColor = nil
        }
        if index >= 0 && index < thumbButtons.count {
            let btn = thumbButtons[index]
            btn.layer?.borderWidth = 2.5
            btn.layer?.borderColor = NSColor.controlAccentColor.cgColor
            btn.scrollToVisible(btn.bounds.insetBy(dx: -40, dy: 0))
            lastHighlightedThumbIndex = index
        } else {
            lastHighlightedThumbIndex = -1
        }
    }

    @objc private func thumbnailClicked(_ sender: NSButton) { showPhoto(at: sender.tag) }

    // MARK: - Inspector

    private func updateInspector(for url: URL) {
        inspectorLoadToken += 1
        let token = inspectorLoadToken
        prefetchQueue.async { [weak self] in
            let rows = ImageUtils.readMetadata(for: url)
            DispatchQueue.main.async {
                guard let self = self, self.inspectorLoadToken == token else { return }
                for v in self.inspectorStack.arrangedSubviews {
                    self.inspectorStack.removeArrangedSubview(v)
                    v.removeFromSuperview()
                }
                for (key, value) in rows {
                    let box = NSStackView()
                    box.orientation = .vertical
                    box.alignment = .leading
                    box.spacing = 2
                    let kLbl = NSTextField(labelWithString: key)
                    kLbl.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
                    kLbl.textColor = .secondaryLabelColor
                    let vLbl = NSTextField(wrappingLabelWithString: value)
                    vLbl.font = NSFont.systemFont(ofSize: 12.5)
                    vLbl.isSelectable = true
                    vLbl.preferredMaxLayoutWidth = 256
                    box.addArrangedSubview(kLbl)
                    box.addArrangedSubview(vLbl)
                    self.inspectorStack.addArrangedSubview(box)
                }
            }
        }
    }

    // MARK: - Navigation, Zoom & File Actions

    @objc private func prevPhotoAction() {
        guard !folderImages.isEmpty else { return }
        showPhoto(at: (currentIndex - 1 + folderImages.count) % folderImages.count)
    }

    @objc private func nextPhotoAction() {
        guard !folderImages.isEmpty else { return }
        showPhoto(at: (currentIndex + 1) % folderImages.count)
    }

    @objc private func firstPhotoAction() { showPhoto(at: 0) }
    @objc private func lastPhotoAction() { showPhoto(at: folderImages.count - 1) }

    @objc private func zoomInAction() {
        guard currentOriginalImage != nil, !isCropping else { return }
        fitMode = false
        scrollView.magnification = min(scrollView.maxMagnification, scrollView.magnification * 1.25)
        updateZoomLabel()
    }

    @objc private func zoomOutAction() {
        guard currentOriginalImage != nil, !isCropping else { return }
        fitMode = false
        scrollView.magnification = max(scrollView.minMagnification, scrollView.magnification / 1.25)
        updateZoomLabel()
    }

    @objc private func fitToWindowAction() { fitToWindow() }

    @objc private func actualSizeAction() {
        guard currentOriginalImage != nil, !isCropping else { return }
        fitMode = false
        scrollView.magnification = 1.0
        updateZoomLabel()
    }

    @objc private func rotateLeftAction() {
        guard currentOriginalImage != nil else { return }
        cancelCropAction()
        editState.rotationDeg = (editState.rotationDeg - 90 + 360) % 360
        renderCurrentImage(refit: fitMode)
    }

    @objc private func rotateRightAction() {
        guard currentOriginalImage != nil else { return }
        cancelCropAction()
        editState.rotationDeg = (editState.rotationDeg + 90) % 360
        renderCurrentImage(refit: fitMode)
    }

    @objc private func flipHorizontalAction() {
        guard currentOriginalImage != nil else { return }
        cancelCropAction()
        editState.flipH.toggle()
        renderCurrentImage(refit: fitMode)
    }

    @objc private func flipVerticalAction() {
        guard currentOriginalImage != nil else { return }
        cancelCropAction()
        editState.flipV.toggle()
        renderCurrentImage(refit: fitMode)
    }

    @objc private func sortChangedAction() {
        let idx = sortPopup.indexOfSelectedItem
        guard idx >= 0 && idx < SortMode.allCases.count else { return }
        sortMode = SortMode.allCases[idx]
        savePreferences()
        guard let folder = currentFolder else { return }
        let activeURL = (currentIndex >= 0 && currentIndex < folderImages.count) ? folderImages[currentIndex] : nil
        folderImages = ImageUtils.scanFolder(folder, sortMode: sortMode)
        rebuildFilmstrip()
        if let active = activeURL, let newIdx = folderImages.firstIndex(of: active) {
            showPhoto(at: newIdx)
        } else if !folderImages.isEmpty {
            showPhoto(at: 0)
        }
    }

    @objc private func toggleFilmstripAction() {
        showFilmstrip.toggle()
        filmstripHeightConstraint.constant = showFilmstrip ? 94 : 0
        savePreferences()
        if fitMode && currentOriginalImage != nil && !isCropping {
            DispatchQueue.main.async { self.fitToWindow() }
        }
    }

    @objc private func toggleThemeAction() {
        isDarkMode.toggle()
        applyTheme()
        savePreferences()
    }

    @objc private func toggleFullscreenAction() { window.toggleFullScreen(nil) }

    @objc private func toggleSlideshowAction() {
        if slideshowTimer != nil {
            stopSlideshow()
        } else {
            guard folderImages.count >= 2 else { return }
            cancelCropAction()
            slideshowButton.title = "Pause"
            slideshowButton.image = symbolImage("pause.fill")
            slideshowTimer = Timer.scheduledTimer(withTimeInterval: slideshowInterval, repeats: true) { [weak self] _ in
                self?.nextPhotoAction()
            }
            statusLabel.stringValue = "Slideshow playing (\(Int(slideshowInterval))s per photo) — Press Space to pause."
        }
    }

    private func stopSlideshow() {
        slideshowTimer?.invalidate()
        slideshowTimer = nil
        slideshowButton?.title = "Play"
        slideshowButton?.image = symbolImage("play.fill")
    }

    @objc private func setSlideshowIntervalMenu(_ sender: NSMenuItem) {
        slideshowInterval = TimeInterval(max(1, sender.tag))
        savePreferences()
        if slideshowTimer != nil { stopSlideshow(); toggleSlideshowAction() }
        statusLabel.stringValue = "Slideshow interval set to \(Int(slideshowInterval)) seconds."
    }

    @objc private func copyCurrentImage() {
        guard let img = imageView.image else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([img])
        statusLabel.stringValue = "Copied image to clipboard."
    }

    @objc private func revealInFinder() {
        guard currentIndex >= 0 && currentIndex < folderImages.count else { return }
        NSWorkspace.shared.activateFileViewerSelecting([folderImages[currentIndex]])
    }

    @objc private func saveEditedCopy() {
        guard let orig = currentOriginalImage, currentIndex >= 0 && currentIndex < folderImages.count else { return }
        let exportImg = ImageUtils.processImage(orig, state: editState)
        let src = folderImages[currentIndex]

        let panel = NSSavePanel()
        panel.directoryURL = src.deletingLastPathComponent()
        let base = src.deletingPathExtension().lastPathComponent
        let ext = (src.pathExtension.lowercased() == "jpg" || src.pathExtension.lowercased() == "jpeg") ? "jpg" : "png"
        panel.nameFieldStringValue = "\(base)_edited.\(ext)"
        panel.allowedContentTypes = [UTType.jpeg, UTType.png]

        // Accessory Export Options (Resize & JPEG Quality)
        let acc = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 64))
        let accStack = NSStackView(frame: acc.bounds)
        accStack.orientation = .horizontal
        accStack.alignment = .centerY
        accStack.spacing = 12
        accStack.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)

        let sizeLbl = NSTextField(labelWithString: "Max Size:")
        let sizePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        sizePopup.addItems(withTitles: ["Original", "2048 px", "1920 px", "1080 px"])

        let qualLbl = NSTextField(labelWithString: "JPEG Quality:")
        let qualPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        qualPopup.addItems(withTitles: ["95% (Best)", "88% (High)", "75% (Web)"])

        for v in [sizeLbl, sizePopup, qualLbl, qualPopup] { accStack.addArrangedSubview(v) }
        acc.addSubview(accStack)
        panel.accessoryView = acc

        if panel.runModal() == .OK, let dest = panel.url {
            let maxDims: [CGFloat?] = [nil, 2048, 1920, 1080]
            let quals: [Double] = [0.95, 0.88, 0.75]
            let chosenDim = maxDims[max(0, min(sizePopup.indexOfSelectedItem, maxDims.count - 1))]
            let chosenQual = quals[max(0, min(qualPopup.indexOfSelectedItem, quals.count - 1))]
            do {
                try ImageUtils.saveImage(exportImg, to: dest, jpegQuality: chosenQual, maxDimension: chosenDim)
                statusLabel.stringValue = "Exported copy: \(dest.lastPathComponent)"
                if dest.deletingLastPathComponent().standardizedFileURL == currentFolder?.standardizedFileURL {
                    openURL(dest)
                }
            } catch {
                let alert = NSAlert()
                alert.messageText = "Export Failed"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    @objc private func renameCurrentPhoto() {
        guard currentIndex >= 0 && currentIndex < folderImages.count else { return }
        let src = folderImages[currentIndex]
        let alert = NSAlert()
        alert.messageText = "Rename Photo"
        alert.informativeText = "Enter a new filename within this folder:"
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        input.stringValue = src.lastPathComponent
        alert.accessoryView = input

        if alert.runModal() == .alertFirstButtonReturn {
            let newName = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !newName.isEmpty, newName != src.lastPathComponent else { return }
            let dest = src.deletingLastPathComponent().appendingPathComponent(newName)
            do {
                try FileManager.default.moveItem(at: src, to: dest)
                openURL(dest)
            } catch {
                let err = NSAlert()
                err.messageText = "Rename Failed"
                err.informativeText = error.localizedDescription
                err.runModal()
            }
        }
    }

    @objc private func moveToTrashAction() {
        guard currentIndex >= 0 && currentIndex < folderImages.count else { return }
        let url = folderImages[currentIndex]
        let alert = NSAlert()
        alert.messageText = "Move \"\(url.lastPathComponent)\" to Trash?"
        alert.informativeText = "You can restore it later from macOS Trash."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            let oldIdx = currentIndex
            folderImages.remove(at: oldIdx)
            if folderImages.isEmpty {
                currentIndex = -1
                currentOriginalImage = nil
                imageView.image = nil
                histogramView.update(with: nil)
                emptyCard.isHidden = false
                counterLabel.stringValue = "0 / 0"
                clearFilmstrip()
                statusLabel.stringValue = "Moved \(url.lastPathComponent) to Trash. Folder has no more photos."
            } else {
                rebuildFilmstrip()
                showPhoto(at: min(oldIdx, folderImages.count - 1))
                statusLabel.stringValue = "Moved \(url.lastPathComponent) to Trash."
            }
        } catch {
            let err = NSAlert()
            err.messageText = "Could not move to Trash"
            err.informativeText = error.localizedDescription
            err.runModal()
        }
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        if let iconURL = ImageUtils.bundledAssetURL(named: "app_icon_512.png"),
           let iconImg = NSImage(contentsOf: iconURL) {
            alert.icon = iconImg
        }
        alert.messageText = "MacPhotoView 2.2 Studio"
        alert.informativeText = "100% native macOS photo viewer & studio built purely with Apple Swift, AppKit, CoreImage, and ImageIO — zero external dependencies.\n\nStrictly browses only the images inside your opened folder, with Interactive Crop, 12 GPU Filters, Auto-Enhance, Before/After Compare, Live RGB Histogram, and Custom Export."
        alert.runModal()
    }

    // MARK: - Keyboard Routing

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control])
        guard mods.isEmpty else { return false }

        if isCropping {
            if event.keyCode == 53 { cancelCropAction(); return true }
            if event.keyCode == 36 || event.keyCode == 76 { applyCropAction(); return true }
            return false
        }

        switch event.keyCode {
        case 123: prevPhotoAction(); return true
        case 124: nextPhotoAction(); return true
        case 115: firstPhotoAction(); return true
        case 119: lastPhotoAction(); return true
        case 49: toggleSlideshowAction(); return true
        case 51, 117: moveToTrashAction(); return true
        case 53:
            if window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
                return true
            }
            return false
        default:
            break
        }

        guard let chars = event.charactersIgnoringModifiers?.lowercased() else { return false }
        switch chars {
        case "+", "=": zoomInAction(); return true
        case "-": zoomOutAction(); return true
        case "0", "f": fitToWindowAction(); return true
        case "1": actualSizeAction(); return true
        case "[": rotateLeftAction(); return true
        case "]": rotateRightAction(); return true
        case "a": toggleAutoEnhanceAction(); return true
        case "\\": toggleCompareAction(); return true
        case "c": toggleCropModeAction(); return true
        case "e": toggleEditPanelAction(); return true
        case "h": flipHorizontalAction(); return true
        case "v": flipVerticalAction(); return true
        case "i": toggleInfoPanelAction(); return true
        case "b": toggleFilmstripAction(); return true
        default: return false
        }
    }
}

// MARK: - Single-Instance Manager (Swift 6 Safe: O_EXLOCK | O_NONBLOCK)

extension Notification.Name {
    static let macPhotoViewActivate = Notification.Name("com.macphotoview.mac.Activate")
}

final class SingleInstanceManager {
    static let shared = SingleInstanceManager()
    private var lockFD: Int32 = -1
    private let bundleId = "com.macphotoview.mac"

    func acquireOrActivateExisting(forwardingPath: String?) -> Bool {
        let cacheDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/\(bundleId)", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let lockPath = cacheDir.appendingPathComponent("instance.lock").path

        let fd = Darwin.open(lockPath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, S_IRUSR | S_IWUSR)
        if fd >= 0 {
            lockFD = fd
            let pidStr = "\(ProcessInfo.processInfo.processIdentifier)\n"
            _ = ftruncate(fd, 0)
            _ = pidStr.withCString { Darwin.write(fd, $0, strlen($0)) }
            return true
        }

        if errno == EWOULDBLOCK || errno == EAGAIN {
            var info: [AnyHashable: Any]? = nil
            if let p = forwardingPath, !p.isEmpty {
                info = ["path": p]
            }
            DistributedNotificationCenter.default().postNotificationName(
                .macPhotoViewActivate,
                object: nil,
                userInfo: info,
                deliverImmediately: true
            )
            let myPID = ProcessInfo.processInfo.processIdentifier
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
            for app in running where app.processIdentifier != myPID {
                app.activate(options: [])
            }
            return false
        }

        return true
    }

    func release() {
        if lockFD >= 0 {
            Darwin.close(lockFD)
            lockFD = -1
        }
    }
}

// MARK: - Entry Point

let forwardPath: String? = CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-psn_") }
if !SingleInstanceManager.shared.acquireOrActivateExisting(forwardingPath: forwardPath) {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
