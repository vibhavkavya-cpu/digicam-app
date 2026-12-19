import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Every look the camera can apply.
///
/// The first two are the signature looks of this app: they turn a modern
/// iPhone 13 photo into something close to what an iPhone 5s or iPhone 6
/// produced. The rest are the live filters of the iOS 12 Camera app.
enum CameraFilter: Int, CaseIterable {
    case iphone5s
    case iphone6
    case original
    case mono
    case tonal
    case noir
    case fade
    case chrome
    case process
    case transfer
    case instant

    var title: String {
        switch self {
        case .iphone5s: return "iPhone 5s"
        case .iphone6: return "iPhone 6"
        case .original: return "None"
        case .mono: return "Mono"
        case .tonal: return "Tonal"
        case .noir: return "Noir"
        case .fade: return "Fade"
        case .chrome: return "Chrome"
        case .process: return "Process"
        case .transfer: return "Transfer"
        case .instant: return "Instant"
        }
    }

    var isIPhoneLook: Bool {
        self == .iphone5s || self == .iphone6
    }
}

/// Builds Core Image filter chains. All functions are pure: they return a new
/// CIImage and never render. Rendering happens in `context`.
enum FilterEngine {
    /// Shared context. Safe to call from several threads.
    static let context = CIContext(options: [.cacheIntermediates: false])

    /// Applies a filter. `hdr` adds a soft tone curve that protects highlights
    /// (an approximation of the HDR state of the old Camera app).
    static func apply(_ filter: CameraFilter, to input: CIImage, hdr: Bool = false, includeGrain: Bool = true) -> CIImage {
        let extent = input.extent
        var image = input

        switch filter {
        case .iphone5s:
            image = iphoneLook(input, model: .fiveS, includeGrain: includeGrain)
        case .iphone6:
            image = iphoneLook(input, model: .six, includeGrain: includeGrain)
        case .original:
            break
        case .mono:
            let f = CIFilter.photoEffectMono(); f.inputImage = image; image = f.outputImage ?? image
        case .tonal:
            let f = CIFilter.photoEffectTonal(); f.inputImage = image; image = f.outputImage ?? image
        case .noir:
            let f = CIFilter.photoEffectNoir(); f.inputImage = image; image = f.outputImage ?? image
        case .fade:
            let f = CIFilter.photoEffectFade(); f.inputImage = image; image = f.outputImage ?? image
        case .chrome:
            let f = CIFilter.photoEffectChrome(); f.inputImage = image; image = f.outputImage ?? image
        case .process:
            let f = CIFilter.photoEffectProcess(); f.inputImage = image; image = f.outputImage ?? image
        case .transfer:
            let f = CIFilter.photoEffectTransfer(); f.inputImage = image; image = f.outputImage ?? image
        case .instant:
            let f = CIFilter.photoEffectInstant(); f.inputImage = image; image = f.outputImage ?? image
        }

        if hdr {
            image = hdrTone(image)
        }
        return image.cropped(to: extent)
    }

    // MARK: - iPhone 5s / iPhone 6 look

    private enum LookModel {
        case fiveS
        case six
    }

    /// The old 8 MP cameras (iPhone 5s and iPhone 6) differed from the iPhone 13:
    /// - a small sensor and a small lens: a little soft, low dynamic range
    /// - no Smart HDR: highlights roll off, shadows lift and carry noise
    /// - visible fine grain and a soft vignette
    /// - simple white balance: the 5s is a touch cooler, the 6 is warmer
    private static func iphoneLook(_ input: CIImage, model: LookModel, includeGrain: Bool) -> CIImage {
        let extent = input.extent
        guard extent.width > 1, extent.height > 1 else { return input }
        // Scale pixel radii with the image so the preview and the 8 MP photo look alike.
        let k = max(0.45, min(1.6, extent.width / 2448))
        var image = input

        // 1. Sensor softness.
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = image
        blur.radius = Float((model == .fiveS ? 0.80 : 1.00) * k)
        if let out = blur.outputImage?.cropped(to: extent) { image = out }

        // 2. White balance.
        let wb = CIFilter.temperatureAndTint()
        wb.inputImage = image
        wb.neutral = CIVector(x: 6500, y: 0)
        wb.targetNeutral = model == .fiveS
            ? CIVector(x: 6900, y: 3)
            : CIVector(x: 5900, y: -4)
        if let out = wb.outputImage?.cropped(to: extent) { image = out }

        // 3. Tone curve: lifted blacks and rolled-off highlights.
        let curve = CIFilter.toneCurve()
        curve.inputImage = image
        if model == .fiveS {
            curve.point0 = CGPoint(x: 0.0, y: 0.035)
            curve.point1 = CGPoint(x: 0.25, y: 0.255)
            curve.point2 = CGPoint(x: 0.5, y: 0.50)
            curve.point3 = CGPoint(x: 0.75, y: 0.75)
            curve.point4 = CGPoint(x: 1.0, y: 0.965)
        } else {
            curve.point0 = CGPoint(x: 0.0, y: 0.048)
            curve.point1 = CGPoint(x: 0.25, y: 0.27)
            curve.point2 = CGPoint(x: 0.5, y: 0.50)
            curve.point3 = CGPoint(x: 0.75, y: 0.735)
            curve.point4 = CGPoint(x: 1.0, y: 0.95)
        }
        if let out = curve.outputImage?.cropped(to: extent) { image = out }

        // 4. Saturation, contrast and brightness.
        let controls = CIFilter.colorControls()
        controls.inputImage = image
        controls.saturation = model == .fiveS ? 0.90 : 1.05
        controls.contrast = model == .fiveS ? 0.95 : 1.03
        controls.brightness = model == .fiveS ? 0.0 : 0.02
        if let out = controls.outputImage?.cropped(to: extent) { image = out }

        // 5. Colour cast: cooler blue in the shadows of the 5s, a warm cast on the 6.
        let matrix = CIFilter.colorMatrix()
        matrix.inputImage = image
        if model == .fiveS {
            matrix.rVector = CIVector(x: 1.00, y: 0, z: 0, w: 0)
            matrix.gVector = CIVector(x: 0, y: 1.00, z: 0, w: 0)
            matrix.bVector = CIVector(x: 0, y: 0, z: 1.05, w: 0)
            matrix.biasVector = CIVector(x: 0.004, y: 0.006, z: 0.012, w: 0)
        } else {
            matrix.rVector = CIVector(x: 1.08, y: 0, z: 0, w: 0)
            matrix.gVector = CIVector(x: 0, y: 1.00, z: 0, w: 0)
            matrix.bVector = CIVector(x: 0, y: 0, z: 0.90, w: 0)
            matrix.biasVector = CIVector(x: 0.014, y: 0.006, z: 0.0, w: 0)
        }
        if let out = matrix.outputImage?.cropped(to: extent) { image = out }

        // 6. Highlight glow (bloom).
        let bloom = CIFilter.bloom()
        bloom.inputImage = image
        bloom.intensity = model == .fiveS ? 0.18 : 0.26
        bloom.radius = Float((model == .fiveS ? 6.0 : 8.0) * k)
        if let out = bloom.outputImage?.cropped(to: extent) { image = out }

        // 7. Lens vignette.
        let vignette = CIFilter.vignette()
        vignette.inputImage = image
        vignette.intensity = model == .fiveS ? 0.34 : 0.28
        vignette.radius = model == .fiveS ? 1.9 : 2.1
        if let out = vignette.outputImage?.cropped(to: extent) { image = out }

        // 8. Fine sensor grain. One fixed noise sheet keeps the grain even and fast.
        if includeGrain, let sheet = grainSheet {
            let noise = sheet
                .transformed(by: CGAffineTransform(scaleX: 1.35, y: 1.35))
                .cropped(to: extent)
            let blend = CIFilter.softLightBlendMode()
            blend.inputImage = noise
            blend.backgroundImage = image
            if let out = blend.outputImage?.cropped(to: extent) { image = out }
        }
        return image
    }

    /// One fixed sheet of monochrome noise, large enough for every photo size.
    private static let grainSheet: CIImage? = {
        guard let random = CIFilter.randomGenerator().outputImage else { return nil }
        let sheet = CGRect(x: 0, y: 0, width: 2816, height: 2816)
        let mono = CIFilter.colorControls()
        mono.inputImage = random.cropped(to: sheet)
        mono.saturation = 0
        mono.contrast = 0.60
        return mono.outputImage?.cropped(to: sheet)
    }()

    // MARK: - HDR approximation

    private static func hdrTone(_ input: CIImage) -> CIImage {
        let curve = CIFilter.toneCurve()
        curve.inputImage = input
        curve.point0 = CGPoint(x: 0.0, y: 0.0)
        curve.point1 = CGPoint(x: 0.22, y: 0.26)
        curve.point2 = CGPoint(x: 0.50, y: 0.54)
        curve.point3 = CGPoint(x: 0.80, y: 0.81)
        curve.point4 = CGPoint(x: 1.0, y: 0.95)
        return curve.outputImage?.cropped(to: input.extent) ?? input
    }

    // MARK: - Helpers

    /// A smaller copy of a live frame (long side 960 px) so the preview stays smooth.
    static func previewSize(_ image: CIImage, maxDimension: CGFloat = 960) -> CIImage {
        let e = image.extent
        let longest = max(e.width, e.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        return normalized(image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)))
    }

    /// Renders a CIImage to a UIImage. Use for a single image, not for preview frames.
    static func render(_ image: CIImage) -> UIImage? {
        let extent = normalized(image).extent.integral
        guard extent.width > 0, extent.height > 0,
              let cg = context.createCGImage(normalized(image), from: extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Moves the extent origin to (0, 0).
    static func normalized(_ image: CIImage) -> CIImage {
        let e = image.extent
        if e.minX == 0 && e.minY == 0 { return image }
        return image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
    }
}
