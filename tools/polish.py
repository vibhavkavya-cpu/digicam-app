#!/usr/bin/env python3
"""Build 8: stronger 5s/6 looks, visible grain, carousel start fix, live thumbnails, snapshot throttle."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FE = "Digicam/Camera/FilterEngine.swift"
CC = "Digicam/Camera/CameraController.swift"
VC = "Digicam/Camera/CameraViewController.swift"
MC = "Digicam/Camera/ModeCarouselView.swift"
WF = ".github/workflows/build-ipa.yml"

EDITS = [
    # FilterEngine
    (FE, "blur.radius = Float((model == .fiveS ? 0.65 : 0.85) * k)",
         "blur.radius = Float((model == .fiveS ? 0.80 : 1.00) * k)"),
    (FE, "CIVector(x: 6700, y: 2)", "CIVector(x: 6900, y: 3)"),
    (FE, "CIVector(x: 6050, y: -2)", "CIVector(x: 5900, y: -4)"),
    # iPhone 6 curve first (unique values), then the iPhone 5s curve
    (FE, "curve.point0 = CGPoint(x: 0.0, y: 0.035)", "curve.point0 = CGPoint(x: 0.0, y: 0.048)"),
    (FE, "curve.point1 = CGPoint(x: 0.25, y: 0.265)", "curve.point1 = CGPoint(x: 0.25, y: 0.27)"),
    (FE, "curve.point2 = CGPoint(x: 0.5, y: 0.505)", "curve.point2 = CGPoint(x: 0.5, y: 0.50)"),
    (FE, "curve.point3 = CGPoint(x: 0.75, y: 0.74)", "curve.point3 = CGPoint(x: 0.75, y: 0.735)"),
    (FE, "curve.point4 = CGPoint(x: 1.0, y: 0.965)", "curve.point4 = CGPoint(x: 1.0, y: 0.95)"),
    (FE, "curve.point0 = CGPoint(x: 0.0, y: 0.025)", "curve.point0 = CGPoint(x: 0.0, y: 0.035)"),
    (FE, "curve.point1 = CGPoint(x: 0.25, y: 0.26)", "curve.point1 = CGPoint(x: 0.25, y: 0.255)"),
    (FE, "curve.point2 = CGPoint(x: 0.5, y: 0.51)", "curve.point2 = CGPoint(x: 0.5, y: 0.50)"),
    (FE, "curve.point4 = CGPoint(x: 1.0, y: 0.975)", "curve.point4 = CGPoint(x: 1.0, y: 0.965)"),
    (FE, "controls.saturation = model == .fiveS ? 0.93 : 1.04",
         "controls.saturation = model == .fiveS ? 0.90 : 1.05"),
    (FE, "controls.contrast = model == .fiveS ? 0.97 : 1.02",
         "controls.contrast = model == .fiveS ? 0.95 : 1.03"),
    (FE, "controls.brightness = model == .fiveS ? 0.0 : 0.01",
         "controls.brightness = model == .fiveS ? 0.0 : 0.02"),
    (FE, "matrix.rVector = CIVector(x: 1.02, y: 0, z: 0, w: 0)",
         "matrix.rVector = CIVector(x: 1.00, y: 0, z: 0, w: 0)"),
    (FE, "matrix.bVector = CIVector(x: 0, y: 0, z: 1.03, w: 0)",
         "matrix.bVector = CIVector(x: 0, y: 0, z: 1.05, w: 0)"),
    (FE, "matrix.biasVector = CIVector(x: 0.004, y: 0.004, z: 0.008, w: 0)",
         "matrix.biasVector = CIVector(x: 0.004, y: 0.006, z: 0.012, w: 0)"),
    (FE, "matrix.rVector = CIVector(x: 1.05, y: 0, z: 0, w: 0)",
         "matrix.rVector = CIVector(x: 1.08, y: 0, z: 0, w: 0)"),
    (FE, "matrix.bVector = CIVector(x: 0, y: 0, z: 0.94, w: 0)",
         "matrix.bVector = CIVector(x: 0, y: 0, z: 0.90, w: 0)"),
    (FE, "matrix.biasVector = CIVector(x: 0.010, y: 0.004, z: 0.0, w: 0)",
         "matrix.biasVector = CIVector(x: 0.014, y: 0.006, z: 0.0, w: 0)"),
    (FE, "bloom.intensity = model == .fiveS ? 0.14 : 0.20",
         "bloom.intensity = model == .fiveS ? 0.18 : 0.26"),
    (FE, "bloom.radius = Float((model == .fiveS ? 5.0 : 7.0) * k)",
         "bloom.radius = Float((model == .fiveS ? 6.0 : 8.0) * k)"),
    (FE, "vignette.intensity = model == .fiveS ? 0.28 : 0.24",
         "vignette.intensity = model == .fiveS ? 0.34 : 0.28"),
    (FE, "CGAffineTransform(scaleX: 1.2, y: 1.2)", "CGAffineTransform(scaleX: 1.35, y: 1.35)"),
    (FE, "mono.contrast = 0.40", "mono.contrast = 0.60"),

    # CameraController: snapshot at most every 0.25 s
    (CC, "    private let latestSnapshot = LockedValue<CIImage?>(nil)",
         "    private let latestSnapshot = LockedValue<CIImage?>(nil)\n"
         "    private var lastSnapshotTime: CFAbsoluteTime = 0"),
    (CC, "        updateSnapshot(from: upright)\n",
         "        let now = CFAbsoluteTimeGetCurrent()\n"
         "        if now - lastSnapshotTime > 0.25 {\n"
         "            lastSnapshotTime = now\n"
         "            updateSnapshot(from: upright)\n"
         "        }\n"),

    # ModeCarouselView: center the selected mode after the first layout
    (MC, "    private var buttons: [CameraMode: ModeButton] = [:]",
         "    private var buttons: [CameraMode: ModeButton] = [:]
"
         "    private var didCenterFirst = false"),
    (MC, "        scrollView.contentInset = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)\n    }",
         "        scrollView.contentInset = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)\n"
         "        if !didCenterFirst, bounds.width > 0 {\n"
         "            didCenterFirst = true\n"
         "            let mode = selectedMode\n"
         "            DispatchQueue.main.async { [weak self] in\n"
         "                self?.center(mode, animated: false)\n"
         "            }\n"
         "        }\n"
         "    }"),

    # CameraViewController: fill filter thumbnails when the first frame arrives
    (VC, "    private var isFilterStripOpen = false\n    private var isCapturing = false",
         "    private var isFilterStripOpen = false\n    private var isCapturing = false\n"
         "    private var filterThumbnailsReady = false\n    private var filterThumbnailsInFlight = false"),
    (VC, "            filterStrip.isHidden = false\n            refreshFilterThumbnails()\n",
         "            filterStrip.isHidden = false\n            filterThumbnailsReady = false\n"
         "            refreshFilterThumbnails()\n"),
    (VC, "    private func refreshFilterThumbnails() {\n        guard let snapshot = camera.previewSnapshot() else { return }\n",
         "    private func refreshFilterThumbnails() {\n"
         "        guard !filterThumbnailsReady, !filterThumbnailsInFlight else { return }\n"
         "        guard let snapshot = camera.previewSnapshot() else { return }\n"
         "        filterThumbnailsInFlight = true\n"),
    (VC, "            DispatchQueue.main.async {\n                guard let self = self, self.isFilterStripOpen else { return }\n                self.filterStrip.setThumbnails(images, selected: selected)\n            }",
         "            DispatchQueue.main.async {\n                guard let self = self else { return }\n"
         "                self.filterThumbnailsInFlight = false\n"
         "                guard self.isFilterStripOpen else { return }\n"
         "                self.filterThumbnailsReady = !images.isEmpty\n"
         "                self.filterStrip.setThumbnails(images, selected: selected)\n            }"),
    (VC, "        previewView.display(frame)\n",
         "        previewView.display(frame)\n"
         "        if isFilterStripOpen && !filterThumbnailsReady && !filterThumbnailsInFlight {\n"
         "            refreshFilterThumbnails()\n"
         "        }\n"),

    # Release note wording
    (WF, '--notes "IPA with the Swift runtime included, ad-hoc signed. Sideload with Sideloadly, AltStore or ESign."',
         '--notes "Ad-hoc signed IPA. Sideload with Sideloadly, AltStore or ESign."'),
]


def main():
    files = {}
    for rel, old, new in EDITS:
        if rel not in files:
            files[rel] = (ROOT / rel).read_text(encoding="utf-8")
        text = files[rel]
        n = text.count(old)
        if n != 1:
            sys.exit(f"{rel}: expected 1 match, found {n} for: {old[:70]!r}")
        files[rel] = text.replace(old, new)
    for rel, text in files.items():
        (ROOT / rel).write_text(text, encoding="utf-8")
    print("Build 8 polish applied.")


main()
