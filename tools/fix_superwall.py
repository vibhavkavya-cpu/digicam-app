#!/usr/bin/env python3
"""One-time fix: remove Superwall paywall hooks (they need Xcode 26) and
regenerate the Xcode project without the Superwall package."""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

vc = ROOT / "Digicam/Camera/CameraViewController.swift"
lines = vc.read_text(encoding="utf-8").splitlines(keepends=True)
out = []
i = 0
removed_task = False
while i < len(lines):
    line = lines[i]
    if line.strip() == "import SuperwallKit":
        i += 1
        continue
    if "Task { @MainActor in" in line and "Superwall." in "".join(lines[i:i + 6]):
        depth = line.count("{") - line.count("}")
        i += 1
        while i < len(lines) and depth > 0:
            depth += lines[i].count("{") - lines[i].count("}")
            i += 1
        removed_task = True
        continue
    out.append(line)
    i += 1
vc.write_text("".join(out), encoding="utf-8")

(ROOT / "Digicam/AppDelegate.swift").write_text(
    "import UIKit\n"
    "\n"
    "@main\n"
    "final class AppDelegate: UIResponder, UIApplicationDelegate {\n"
    "    func application(_ application: UIApplication,\n"
    "                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {\n"
    "        true\n"
    "    }\n"
    "\n"
    "    func application(_ application: UIApplication,\n"
    "                     configurationForConnecting connectingSceneSession: UISceneSession,\n"
    "                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {\n"
    "        UISceneConfiguration(name: \"Default Configuration\", sessionRole: connectingSceneSession.role)\n"
    "    }\n"
    "}\n",
    encoding="utf-8",
)

subprocess.check_call([sys.executable, str(ROOT / "tools/gen_xcodeproj.py")])

targets = list((ROOT / "Digicam").rglob("*.swift")) + [ROOT / "Digicam.xcodeproj/project.pbxproj"]
for path in targets:
    if "superwall" in path.read_text(encoding="utf-8").lower():
        sys.exit(f"Superwall reference still present in {path}")
print("Superwall hooks removed; project regenerated. task_block_removed =", removed_task)
