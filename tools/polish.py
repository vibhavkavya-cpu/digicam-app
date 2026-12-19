#!/usr/bin/env python3
"""One-time polish: fix the preview, thumbnails, grain and filter look; embed Swift libs."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def patch(rel, old, new, count=1):
    p = ROOT / rel
    text = p.read_text(encoding="utf-8")
    found = text.count(old)
    if found != count:
        sys.exit(f"{rel}: expected {count} match(es), found {found} for: {old[:70]!r}")
    p.write_text(text.replace(old, new), encoding="utf-8")


def replace_between(rel, start, end, new):
    p = ROOT / rel
    text = p.read_text(encoding="utf-8")
    i = text.find(start)
    if i < 0:
        sys.exit(f"{rel}: start not found: {start[:60]!r}")
    j = text.find(end, i)
    if j < 0:
        sys.exit(f"{rel}: end not found: {end[:60]!r}")
    p.write_text(text[:i] + new + text[j:], encoding="utf-8")


# ---- 1. PreviewView: fill the whole texture (bounds = destination rect) ----
pv = "Digicam/Camera/PreviewView.swift"
replace_between(pv,
    "        let bounds = CGRect(",
    "        commandBuffer.present(drawable)",
    """        let crop = CGRect(
            x: scaled.extent.minX + (fullW - target.width) / 2,
            y: scaled.extent.minY + (fullH - target.height) / 2,
            width: target.width,
            height: target.height
        )
        // Keep the centre of the picture and move it to the origin, so the
        // whole texture is filled.
        let piece = scaled.cropped(to: crop)
        let fitted = piece.transformed(by: CGAffineTransform(translationX: -piece.extent.minX, y: -piece.extent.minY))
        ciContext.render(fitted, to: drawable.texture, commandBuffer: commandBuffer,
                         bounds: CGRect(origin: .zero, size: target), colorSpace: colorSpace)
""")

# ---- 2. FilterEngine: tunings, fixed grain sheet, preview size helper ----
fe = "Digicam/Camera/FilterEngine.swift"
patch(fe,
      "        blur.radius = Float((model == .fiveS ? 0.85 : 1.05) * k)",
      "        blur.radius = Float((model == .fiveS ? 0.65 : 0.85) * k)")
patch(fe,
      "        controls.saturation = model == .fiveS ? 0.90 : 0.97\n"
      "        controls.contrast = model == .fiveS ? 0.98 : 0.95\n",
      "        controls.saturation = model == .fiveS ? 0.93 : 1.04\n"
      "        controls.contrast = model == .fiveS ? 0.97 : 1.02\n")
patch(fe,
      "        bloom.intensity = model == .fiveS ? 0.22 : 0.32\n"
      "        bloom.radius = Float((model == .fiveS ? 6.0 : 9.0) * k)",
      "        bloom.intensity = model == .fiveS ? 0.14 : 0.20\n"
      "        bloom.radius = Float((model == .fiveS ? 5.0 : 7.0) * k)")
patch(fe,
      "        vignette.intensity = model == .fiveS ? 0.40 : 0.35",
      "        vignette.intensity = model == .fiveS ? 0.28 : 0.24")
replace_between(fe,
    "        // 8. Fine sensor grain.",
    "    // MARK: - HDR approximation",
    """        // 8. Fine sensor grain. One fixed noise sheet keeps the grain even and fast.
        if includeGrain, let sheet = grainSheet {
            let noise = sheet
                .transformed(by: CGAffineTransform(scaleX: 1.2, y: 1.2))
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
        mono.contrast = 0.40
        return mono.outputImage?.cropped(to: sheet)
    }()

""")
patch(fe,
      "    /// Renders a CIImage to a UIImage. Use for a single image, not for preview frames.",
      """    /// A smaller copy of a live frame (long side 960 px) so the preview stays smooth.
    static func previewSize(_ image: CIImage, maxDimension: CGFloat = 960) -> CIImage {
        let e = image.extent
        let longest = max(e.width, e.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        return normalized(image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)))
    }

    /// Renders a CIImage to a UIImage. Use for a single image, not for preview frames.""")

# ---- 3. CameraController: clean preview snapshot, small preview frames ----
cc = "Digicam/Camera/CameraController.swift"
patch(cc,
      "    private let latestPixelBuffer = LockedValue<CVPixelBuffer?>(nil)",
      "    private let latestSnapshot = LockedValue<CIImage?>(nil)")
replace_between(cc,
    "    /// A small, unfiltered, square picture of the current scene",
    "\n}\n\n// MARK: - Live frames",
    """    /// A small, unfiltered, square copy of the current scene, used to build
    /// live filter thumbnails. Safe to call from the main thread.
    func previewSnapshot() -> CIImage? {
        latestSnapshot.get()
    }

    /// Renders a 180 px square copy of a live frame. The capture system reuses
    /// the pixel buffer as soon as the callback returns, so the copy is made now.
    private func updateSnapshot(from upright: CIImage) {
        let e = upright.extent
        guard e.width > 1, e.height > 1 else { return }
        let side = min(e.width, e.height)
        let crop = CGRect(x: e.midX - side / 2, y: e.midY - side / 2, width: side, height: side)
        let scale = 180 / side
        let small = FilterEngine.normalized(upright.cropped(to: crop)
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale)))
        if let cg = FilterEngine.context.createCGImage(small, from: small.extent.integral) {
            latestSnapshot.set(CIImage(cgImage: cg))
        }
    }""")
patch(cc,
      """        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        latestPixelBuffer.set(pixelBuffer)
        let upright = uprightImage(from: pixelBuffer)
        frameAspectValue.set(upright.extent.width / max(upright.extent.height, 1))
        let filtered = FilterEngine.apply(filterValue.get(), to: upright, hdr: false, includeGrain: true)
""",
      """        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let upright = uprightImage(from: pixelBuffer)
        frameAspectValue.set(upright.extent.width / max(upright.extent.height, 1))
        updateSnapshot(from: upright)
        let preview = FilterEngine.previewSize(upright)
        let filtered = FilterEngine.apply(filterValue.get(), to: preview, hdr: false, includeGrain: false)
""")

# ---- 4. CameraViewController: no grain on the tiny filter thumbnails ----
patch("Digicam/Camera/CameraViewController.swift",
      "FilterEngine.apply(filter, to: snapshot, hdr: false, includeGrain: true)",
      "FilterEngine.apply(filter, to: snapshot, hdr: false, includeGrain: false)")

# ---- 5. Embed the Swift runtime so the app does not depend on the OS copy ----
patch("tools/gen_xcodeproj.py",
      '        ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),',
      '        ("ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES", "YES"),\n        ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),')
proj = "Digicam.xcodeproj/project.pbxproj"
old = "\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;"
patch(proj, old, "\t\t\t\tALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES = YES;\n" + old, count=2)

print("Polish applied.")
