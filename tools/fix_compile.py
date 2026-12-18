#!/usr/bin/env python3
"""One-time fix for three Swift compile errors reported by Xcode 16.4."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# 1. CATransitionType has no .flip. Use the public UIView flip transition.
vc = ROOT / "Digicam/Camera/CameraViewController.swift"
lines = vc.read_text(encoding="utf-8").splitlines(keepends=True)
out = []
i = 0
done = False
while i < len(lines):
    if lines[i].strip() == "let transition = CATransition()":
        j = i
        while j < len(lines) and lines[j].strip() != "currentZoom = 1":
            j += 1
        if j >= len(lines):
            sys.exit("flip block end not found")
        out.append("        UIView.transition(with: previewView, duration: 0.4, options: [.transitionFlipFromRight, .allowUserInteraction]) {\n")
        out.append("            self.camera.switchCamera()\n")
        out.append("        }\n")
        out.append(lines[j])
        i = j + 1
        done = True
        continue
    out.append(lines[i])
    i += 1
if not done:
    sys.exit("flip block not found")
vc.write_text("".join(out), encoding="utf-8")

# 2. supportedFlashModes holds AVCaptureDevice.FlashMode values.
cc = ROOT / "Digicam/Camera/CameraController.swift"
text = cc.read_text(encoding="utf-8")
old = "output.supportedFlashModes.contains(NSNumber(value: flash.rawValue))"
if old not in text:
    sys.exit("flash mode pattern not found")
cc.write_text(text.replace(old, "output.supportedFlashModes.contains(flash)", 1), encoding="utf-8")

# 3. FilterEngine returns UIImage, so it needs UIKit.
fe = ROOT / "Digicam/Camera/FilterEngine.swift"
text = fe.read_text(encoding="utf-8")
if "import UIKit" not in text:
    fe.write_text("import UIKit\n" + text, encoding="utf-8")

print("Compile fixes applied.")
