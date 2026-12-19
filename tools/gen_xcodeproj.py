#!/usr/bin/env python3
"""Generates Digicam.xcodeproj/project.pbxproj (classic format, objectVersion 56).

Run from the repository root:  python3 tools/gen_xcodeproj.py
"""
from __future__ import annotations

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "Digicam"
BUNDLE_ID = "com.digicam.classic"

SOURCES = [
    ("AppDelegate.swift", "Digicam/AppDelegate.swift"),
    ("SceneDelegate.swift", "Digicam/SceneDelegate.swift"),
    ("CameraViewController.swift", "Digicam/Camera/CameraViewController.swift"),
    ("CameraController.swift", "Digicam/Camera/CameraController.swift"),
    ("PreviewView.swift", "Digicam/Camera/PreviewView.swift"),
    ("FilterEngine.swift", "Digicam/Camera/FilterEngine.swift"),
    ("ShutterButton.swift", "Digicam/Camera/ShutterButton.swift"),
    ("ModeCarouselView.swift", "Digicam/Camera/ModeCarouselView.swift"),
    ("FilterStripView.swift", "Digicam/Camera/FilterStripView.swift"),
    ("PhotoStore.swift", "Digicam/Gallery/PhotoStore.swift"),
    ("GalleryViewController.swift", "Digicam/Gallery/GalleryViewController.swift"),
]
RESOURCES = [("Assets.xcassets", "Digicam/Assets.xcassets")]
OTHER_REFS = [("Info.plist", "Digicam/Info.plist")]


def uid(key: str) -> str:
    return hashlib.md5(key.encode()).hexdigest()[:24].upper()


def q(value: str) -> str:
    """Quote a pbxproj value when it is not a simple identifier."""
    simple = value.replace("_", "").replace(".", "").replace("/", "").replace("$", "").replace("(", "").replace(")", "").replace("-", "")
    if value and simple.isalnum():
        return value
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main() -> None:
    lines: list[str] = []
    add = lines.append

    # UUIDs
    project_id = uid("project")
    main_group = uid("group:main")
    products_group = uid("group:products")
    digicam_group = uid("group:Digicam")
    camera_group = uid("group:Camera")
    gallery_group = uid("group:Gallery")
    product_ref = uid("product:Digicam.app")
    target_id = uid("target:Digicam")
    sources_phase = uid("phase:sources")
    frameworks_phase = uid("phase:frameworks")
    resources_phase = uid("phase:resources")
    project_config_list = uid("configlist:project")
    target_config_list = uid("configlist:target")
    project_debug = uid("config:project:Debug")
    project_release = uid("config:project:Release")
    target_debug = uid("config:target:Debug")
    target_release = uid("config:target:Release")

    def fileref(name: str) -> str:
        return uid("fileref:" + name)

    def buildfile(name: str) -> str:
        return uid("buildfile:" + name)

    add("// !$*UTF8*$!")
    add("{")
    add("\tarchiveVersion = 1;")
    add("\tclasses = {")
    add("\t};")
    add("\tobjectVersion = 56;")
    add("\tobjects = {")
    add("")

    # PBXBuildFile
    add("/* Begin PBXBuildFile section */")
    for name, _ in SOURCES:
        add(f"\t\t{buildfile(name)} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fileref(name)} /* {name} */; }};")
    for name, _ in RESOURCES:
        add(f"\t\t{buildfile(name)} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {fileref(name)} /* {name} */; }};")
    add("/* End PBXBuildFile section */")
    add("")

    # PBXFileReference
    add("/* Begin PBXFileReference section */")
    for name, _ in SOURCES:
        add(f'\t\t{fileref(name)} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {q(name)}; sourceTree = "<group>"; }};')
    for name, _ in RESOURCES:
        add(f'\t\t{fileref(name)} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = {q(name)}; sourceTree = "<group>"; }};')
    for name, _ in OTHER_REFS:
        add(f'\t\t{fileref(name)} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = {q(name)}; sourceTree = "<group>"; }};')
    add(f'\t\t{product_ref} /* {PROJECT_NAME}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {PROJECT_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; }};')
    add("/* End PBXFileReference section */")
    add("")

    # PBXFrameworksBuildPhase
    add("/* Begin PBXFrameworksBuildPhase section */")
    add(f"\t\t{frameworks_phase} /* Frameworks */ = {{")
    add("\t\t\tisa = PBXFrameworksBuildPhase;")
    add("\t\t\tbuildActionMask = 2147483647;")
    add("\t\t\tfiles = (")
    add("\t\t\t);")
    add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    add("\t\t};")
    add("/* End PBXFrameworksBuildPhase section */")
    add("")

    # PBXGroup
    camera_sources = [n for n, p in SOURCES if "/Camera/" in p]
    gallery_sources = [n for n, p in SOURCES if "/Gallery/" in p]
    root_sources = [n for n, p in SOURCES if p.count("/") == 1]

    add("/* Begin PBXGroup section */")
    add(f"\t\t{main_group} = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    add(f"\t\t\t\t{digicam_group} /* {PROJECT_NAME} */,")
    add(f"\t\t\t\t{products_group} /* Products */,")
    add("\t\t\t);")
    add('\t\t\tsourceTree = "<group>";')
    add("\t\t};")

    add(f"\t\t{digicam_group} /* {PROJECT_NAME} */ = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    for name in root_sources:
        add(f"\t\t\t\t{fileref(name)} /* {name} */,")
    add(f"\t\t\t\t{camera_group} /* Camera */,")
    add(f"\t\t\t\t{gallery_group} /* Gallery */,")
    for name, _ in RESOURCES:
        add(f"\t\t\t\t{fileref(name)} /* {name} */,")
    for name, _ in OTHER_REFS:
        add(f"\t\t\t\t{fileref(name)} /* {name} */,")
    add("\t\t\t);")
    add(f"\t\t\tpath = {PROJECT_NAME};")
    add('\t\t\tsourceTree = "<group>";')
    add("\t\t};")

    add(f"\t\t{camera_group} /* Camera */ = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    for name in camera_sources:
        add(f"\t\t\t\t{fileref(name)} /* {name} */,")
    add("\t\t\t);")
    add("\t\t\tpath = Camera;")
    add('\t\t\tsourceTree = "<group>";')
    add("\t\t};")

    add(f"\t\t{gallery_group} /* Gallery */ = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    for name in gallery_sources:
        add(f"\t\t\t\t{fileref(name)} /* {name} */,")
    add("\t\t\t);")
    add("\t\t\tpath = Gallery;")
    add('\t\t\tsourceTree = "<group>";')
    add("\t\t};")

    add(f"\t\t{products_group} /* Products */ = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    add(f"\t\t\t\t{product_ref} /* {PROJECT_NAME}.app */,")
    add("\t\t\t);")
    add("\t\t\tname = Products;")
    add('\t\t\tsourceTree = "<group>";')
    add("\t\t};")
    add("/* End PBXGroup section */")
    add("")

    # PBXNativeTarget
    add("/* Begin PBXNativeTarget section */")
    add(f"\t\t{target_id} /* {PROJECT_NAME} */ = {{")
    add("\t\t\tisa = PBXNativeTarget;")
    add(f"\t\t\tbuildConfigurationList = {target_config_list} /* Build configuration list for PBXNativeTarget \"{PROJECT_NAME}\" */;")
    add("\t\t\tbuildPhases = (")
    add(f"\t\t\t\t{sources_phase} /* Sources */,")
    add(f"\t\t\t\t{frameworks_phase} /* Frameworks */,")
    add(f"\t\t\t\t{resources_phase} /* Resources */,")
    add("\t\t\t);")
    add("\t\t\tbuildRules = (")
    add("\t\t\t);")
    add("\t\t\tdependencies = (")
    add("\t\t\t);")
    add(f"\t\t\tname = {PROJECT_NAME};")
    add("\t\t\tproductName = " + PROJECT_NAME + ";")
    add(f"\t\t\tproductReference = {product_ref} /* {PROJECT_NAME}.app */;")
    add('\t\t\tproductType = "com.apple.product-type.application";')
    add("\t\t};")
    add("/* End PBXNativeTarget section */")
    add("")

    # PBXProject
    add("/* Begin PBXProject section */")
    add(f"\t\t{project_id} /* Project object */ = {{")
    add("\t\t\tisa = PBXProject;")
    add("\t\t\tattributes = {")
    add("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
    add("\t\t\t\tLastSwiftUpdateCheck = 1600;")
    add("\t\t\t\tLastUpgradeCheck = 1600;")
    add("\t\t\t\tTargetAttributes = {")
    add(f"\t\t\t\t\t{target_id} = {{")
    add("\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;")
    add("\t\t\t\t\t};")
    add("\t\t\t\t};")
    add("\t\t\t};")
    add(f'\t\t\tbuildConfigurationList = {project_config_list} /* Build configuration list for PBXProject "{PROJECT_NAME}" */;')
    add("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
    add("\t\t\tdevelopmentRegion = en;")
    add("\t\t\thasScannedForEncodings = 0;")
    add("\t\t\tknownRegions = (")
    add("\t\t\t\ten,")
    add("\t\t\t\tBase,")
    add("\t\t\t);")
    add(f"\t\t\tmainGroup = {main_group};")
    add(f"\t\t\tproductRefGroup = {products_group} /* Products */;")
    add('\t\t\tprojectDirPath = "";')
    add('\t\t\tprojectRoot = "";')
    add("\t\t\ttargets = (")
    add(f"\t\t\t\t{target_id} /* {PROJECT_NAME} */,")
    add("\t\t\t);")
    add("\t\t};")
    add("/* End PBXProject section */")
    add("")

    # PBXResourcesBuildPhase
    add("/* Begin PBXResourcesBuildPhase section */")
    add(f"\t\t{resources_phase} /* Resources */ = {{")
    add("\t\t\tisa = PBXResourcesBuildPhase;")
    add("\t\t\tbuildActionMask = 2147483647;")
    add("\t\t\tfiles = (")
    for name, _ in RESOURCES:
        add(f"\t\t\t\t{buildfile(name)} /* {name} in Resources */,")
    add("\t\t\t);")
    add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    add("\t\t};")
    add("/* End PBXResourcesBuildPhase section */")
    add("")

    # PBXSourcesBuildPhase
    add("/* Begin PBXSourcesBuildPhase section */")
    add(f"\t\t{sources_phase} /* Sources */ = {{")
    add("\t\t\tisa = PBXSourcesBuildPhase;")
    add("\t\t\tbuildActionMask = 2147483647;")
    add("\t\t\tfiles = (")
    for name, _ in SOURCES:
        add(f"\t\t\t\t{buildfile(name)} /* {name} in Sources */,")
    add("\t\t\t);")
    add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    add("\t\t};")
    add("/* End PBXSourcesBuildPhase section */")
    add("")

    # XCBuildConfiguration
    common_project_settings = [
        ("ALWAYS_SEARCH_USER_PATHS", "NO"),
        ("CLANG_ANALYZER_NONNULL", "YES"),
        ("CLANG_ENABLE_MODULES", "YES"),
        ("CLANG_ENABLE_OBJC_ARC", "YES"),
        ("CLANG_ENABLE_OBJC_WEAK", "YES"),
        ("COPY_PHASE_STRIP", "NO"),
        ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
        ("GCC_C_LANGUAGE_STANDARD", "gnu11"),
        ("GCC_NO_COMMON_BLOCKS", "YES"),
        ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
        ("MTL_FAST_MATH", "YES"),
        ("SDKROOT", "iphoneos"),
        ("SWIFT_VERSION", "5.0"),
        ("TARGETED_DEVICE_FAMILY", "1"),
    ]
    debug_project_extra = [
        ("DEBUG_INFORMATION_FORMAT", "dwarf"),
        ("ENABLE_TESTABILITY", "YES"),
        ("GCC_DYNAMIC_NO_PIC", "NO"),
        ("GCC_OPTIMIZATION_LEVEL", "0"),
        ("GCC_PREPROCESSOR_DEFINITIONS", '("DEBUG=1", "$(inherited)")'),
        ("ONLY_ACTIVE_ARCH", "YES"),
        ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "DEBUG"),
        ("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'),
    ]
    release_project_extra = [
        ("DEBUG_INFORMATION_FORMAT", '"dwarf-with-dsym"'),
        ("ENABLE_NS_ASSERTIONS", "NO"),
        ("SWIFT_COMPILATION_MODE", "wholemodule"),
        ("SWIFT_OPTIMIZATION_LEVEL", '"-O"'),
        ("VALIDATE_PRODUCT", "YES"),
    ]
    target_common = [
        ("ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES", "YES"),
        ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
        ("CODE_SIGN_STYLE", "Automatic"),
        ("CURRENT_PROJECT_VERSION", "1"),
        ("GENERATE_INFOPLIST_FILE", "NO"),
        ("INFOPLIST_FILE", "Digicam/Info.plist"),
        ("LD_RUNPATH_SEARCH_PATHS", '("$(inherited)", "@executable_path/Frameworks")'),
        ("MARKETING_VERSION", "1.0"),
        ("PRODUCT_BUNDLE_IDENTIFIER", BUNDLE_ID),
        ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
        ("SWIFT_EMIT_LOC_STRINGS", "YES"),
        ("SWIFT_VERSION", "5.0"),
        ("TARGETED_DEVICE_FAMILY", "1"),
    ]

    def write_config(cid: str, name: str, settings: list[tuple[str, str]]) -> None:
        add(f"\t\t{cid} /* {name} */ = {{")
        add("\t\t\tisa = XCBuildConfiguration;")
        add("\t\t\tbuildSettings = {")
        for key, value in settings:
            add(f"\t\t\t\t{key} = {value};")
        add("\t\t\t};")
        add(f"\t\t\tname = {name};")
        add("\t\t};")

    add("/* Begin XCBuildConfiguration section */")
    write_config(project_debug, "Debug", common_project_settings + debug_project_extra)
    write_config(project_release, "Release", common_project_settings + release_project_extra)
    target_settings = target_common + [("DEVELOPMENT_TEAM", '""')]
    write_config(target_debug, "Debug", target_settings)
    write_config(target_release, "Release", target_settings)
    add("/* End XCBuildConfiguration section */")
    add("")

    # XCConfigurationList
    add("/* Begin XCConfigurationList section */")
    add(f'\t\t{project_config_list} /* Build configuration list for PBXProject "{PROJECT_NAME}" */ = {{')
    add("\t\t\tisa = XCConfigurationList;")
    add("\t\t\tbuildConfigurations = (")
    add(f"\t\t\t\t{project_debug} /* Debug */,")
    add(f"\t\t\t\t{project_release} /* Release */,")
    add("\t\t\t);")
    add("\t\t\tdefaultConfigurationIsVisible = 0;")
    add("\t\t\tdefaultConfigurationName = Release;")
    add("\t\t};")
    add(f'\t\t{target_config_list} /* Build configuration list for PBXNativeTarget "{PROJECT_NAME}" */ = {{')
    add("\t\t\tisa = XCConfigurationList;")
    add("\t\t\tbuildConfigurations = (")
    add(f"\t\t\t\t{target_debug} /* Debug */,")
    add(f"\t\t\t\t{target_release} /* Release */,")
    add("\t\t\t);")
    add("\t\t\tdefaultConfigurationIsVisible = 0;")
    add("\t\t\tdefaultConfigurationName = Release;")
    add("\t\t};")
    add("/* End XCConfigurationList section */")
    add("\t};")
    add(f"\trootObject = {project_id} /* Project object */;")
    add("}")

    proj_dir = ROOT / f"{PROJECT_NAME}.xcodeproj"
    proj_dir.mkdir(exist_ok=True)
    # Remove old scheme files if any.
    (proj_dir / "project.pbxproj").write_text("\n".join(lines) + "\n", encoding="utf-8")

    # Shared scheme so `xcodebuild -scheme Digicam` also works.
    scheme_dir = proj_dir / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{target_id}"
               BuildableName = "{PROJECT_NAME}.app"
               BlueprintName = "{PROJECT_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{target_id}"
            BuildableName = "{PROJECT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{target_id}"
            BuildableName = "{PROJECT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    (scheme_dir / f"{PROJECT_NAME}.xcscheme").write_text(scheme, encoding="utf-8")

    # Report missing files.
    missing = [p for _, p in SOURCES + RESOURCES + OTHER_REFS if not (ROOT / p).exists()]
    if missing:
        print("Missing files (the project will not build until they exist):")
        for m in missing:
            print("  -", m)
    print(f"Wrote {proj_dir / 'project.pbxproj'}")
    print(f"Wrote {scheme_dir / (PROJECT_NAME + '.xcscheme')}")


if __name__ == "__main__":
    main()
