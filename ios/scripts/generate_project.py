#!/usr/bin/env python3
"""Generate the checked-in Xcode project using only Python's standard library.

Run after adding/removing Swift files or adding Config/GoogleService-Info.plist.
IDs are deterministic so regeneration produces reviewable diffs.
"""
from pathlib import Path
import hashlib
import json
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "PushupClub.xcodeproj"
objects = {}


def identifier(name):
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()


def add(label, isa, **values):
    key = identifier(label)
    assert key not in objects, label
    objects[key] = {"isa": isa, **values}
    return key


def plist(value, level=0):
    tab = "\t" * level
    if isinstance(value, dict):
        return "{\n" + "".join("\t" * (level + 1) + json.dumps(k) + " = " + plist(v, level + 1) + ";\n" for k, v in value.items()) + tab + "}"
    if isinstance(value, list):
        return "(\n" + "".join("\t" * (level + 1) + plist(v, level + 1) + ",\n" for v in value) + tab + ")"
    return str(value) if isinstance(value, int) else json.dumps(value, ensure_ascii=False)


def file(path, kind=None):
    if kind is None:
        kind = {".swift": "sourcecode.swift", ".plist": "text.plist.xml", ".xcconfig": "text.xcconfig",
                ".entitlements": "text.plist.entitlements", ".md": "net.daringfireball.markdown",
                ".xcprivacy": "text.xml"}.get(Path(path).suffix, "text")
    return add("file:" + path, "PBXFileReference", lastKnownFileType=kind, name=Path(path).name, path=path, sourceTree="<group>")


def group(name, children):
    return add("group:" + name, "PBXGroup", name=name, children=children, sourceTree="<group>")


def phase(target, kind, files):
    builds = [add("build:" + target + ":" + ref, "PBXBuildFile", fileRef=ref) for ref in files]
    return add("phase:" + target + ":" + kind, kind, buildActionMask=2147483647, files=builds, runOnlyForDeploymentPostprocessing=0)


def configuration_list(name, settings, base=None):
    configs = []
    for mode in ["Debug", "Release"]:
        values = dict(settings)
        values.update({"SWIFT_OPTIMIZATION_LEVEL": "-Onone" if mode == "Debug" else "-O",
                       "DEBUG_INFORMATION_FORMAT": "dwarf" if mode == "Debug" else "dwarf-with-dsym"})
        if mode == "Debug":
            values.update({"ONLY_ACTIVE_ARCH": "YES", "ENABLE_TESTABILITY": "YES", "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "$(inherited) DEBUG", "GCC_PREPROCESSOR_DEFINITIONS": ["$(inherited)", "DEBUG=1"]})
        extra = {"baseConfigurationReference": base} if base else {}
        configs.append(add("config:" + name + mode, "XCBuildConfiguration", name=mode, buildSettings=values, **extra))
    return add("configs:" + name, "XCConfigurationList", buildConfigurations=configs, defaultConfigurationIsVisible=0, defaultConfigurationName="Release")


project_id = identifier("project")
targets = {name: identifier("target:" + name) for name in ["PushupClub", "PushupClubWidget", "PushupClubTests", "PushupClubUITests"]}
base_config = file("Config/Base.xcconfig")
config_files = [base_config] + [file(str(p.relative_to(ROOT))) for p in sorted((ROOT / "Config").iterdir()) if p.name != "Base.xcconfig" and p.name != "Local.xcconfig" and p.suffix in [".plist", ".entitlements", ".example"]]
app_files = [file(str(p.relative_to(ROOT))) for p in sorted((ROOT / "PushupClub").rglob("*.swift"))]
widget_files = [file("PushupClubWidget/PushupClubWidget.swift")]
widget_privacy = file("PushupClubWidget/PrivacyInfo.xcprivacy")
unit_files = [file(str(p.relative_to(ROOT))) for p in sorted((ROOT / "PushupClubTests").glob("*.swift"))]
ui_files = [file(str(p.relative_to(ROOT))) for p in sorted((ROOT / "PushupClubUITests").glob("*.swift"))]
privacy = file("PushupClub/Resources/PrivacyInfo.xcprivacy")
resources = [file("PushupClub/Resources/Assets.xcassets", "folder.assetcatalog"), privacy, file("PushupClub/Resources/Privacy.md")]
google = ROOT / "Config/GoogleService-Info.plist"
if google.exists():
    google_ref = next(ref for ref in config_files if objects[ref].get("path") == "Config/GoogleService-Info.plist")
    resources.append(google_ref)

core_package = add("package:core", "XCLocalSwiftPackageReference", relativePath="PushupCore")
firebase = add("package:firebase", "XCRemoteSwiftPackageReference", repositoryURL="https://github.com/firebase/firebase-ios-sdk.git", requirement={"kind": "exactVersion", "version": "13.2.0"})
google_package = add("package:google", "XCRemoteSwiftPackageReference", repositoryURL="https://github.com/google/GoogleSignIn-iOS.git", requirement={"kind": "exactVersion", "version": "10.1.0"})


def package_product(target, package, name):
    return add("product:" + target + name, "XCSwiftPackageProductDependency", package=package, productName=name)


app_products = [package_product("app", package, name) for package, name in [(core_package, "PushupCore"), (firebase, "FirebaseCore"), (firebase, "FirebaseAuth"), (firebase, "FirebaseFirestore"), (google_package, "GoogleSignIn"), (google_package, "GoogleSignInSwift")]]
unit_products = [package_product("tests", core_package, "PushupCore")]


def frameworks(target, products):
    builds = [add("framework:" + target + product, "PBXBuildFile", productRef=product) for product in products]
    return add("phase:" + target + ":frameworks", "PBXFrameworksBuildPhase", buildActionMask=2147483647, files=builds, runOnlyForDeploymentPostprocessing=0)


product_refs = {}
for name in targets:
    extension = "app" if name == "PushupClub" else "appex" if name == "PushupClubWidget" else "xctest"
    kind = "wrapper.application" if extension == "app" else "wrapper.app-extension" if extension == "appex" else "wrapper.cfbundle"
    product_refs[name] = add("output:" + name, "PBXFileReference", explicitFileType=kind, includeInIndex=0, path=name + "." + extension, sourceTree="BUILT_PRODUCTS_DIR")


def dependency(from_name, to_name):
    proxy = add("proxy:" + from_name + to_name, "PBXContainerItemProxy", containerPortal=project_id, proxyType=1, remoteGlobalIDString=targets[to_name], remoteInfo=to_name)
    return add("dependency:" + from_name + to_name, "PBXTargetDependency", target=targets[to_name], targetProxy=proxy)


embed_file = add("embed:widget", "PBXBuildFile", fileRef=product_refs["PushupClubWidget"], settings={"ATTRIBUTES": ["RemoveHeadersOnCopy"]})
embed = add("embed:extensions", "PBXCopyFilesBuildPhase", buildActionMask=2147483647, dstPath="", dstSubfolderSpec=13, files=[embed_file], name="Embed App Extensions", runOnlyForDeploymentPostprocessing=0)
common = {"CODE_SIGN_STYLE": "Automatic", "PRODUCT_NAME": "$(TARGET_NAME)", "SWIFT_VERSION": "5.0", "TARGETED_DEVICE_FAMILY": "1,2", "IPHONEOS_DEPLOYMENT_TARGET": "17.0", "SWIFT_EMIT_LOC_STRINGS": "YES"}
for name, sources, products in [("PushupClub", app_files, app_products), ("PushupClubWidget", widget_files, []), ("PushupClubTests", unit_files, unit_products), ("PushupClubUITests", ui_files, [])]:
    settings = dict(common)
    deps = []
    target_phases = [phase(name, "PBXSourcesBuildPhase", sources), frameworks(name, products)]
    if name == "PushupClub":
        settings.update({"PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_IDENTIFIER)", "INFOPLIST_FILE": "Config/Info.plist", "GENERATE_INFOPLIST_FILE": "NO", "CODE_SIGN_ENTITLEMENTS": "Config/PushupClub.entitlements", "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon", "ENABLE_PREVIEWS": "YES", "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"]})
        target_phases += [phase(name, "PBXResourcesBuildPhase", resources), embed]
        deps = [dependency(name, "PushupClubWidget")]
        product_type = "com.apple.product-type.application"
    elif name == "PushupClubWidget":
        settings.update({"PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_IDENTIFIER).widget", "INFOPLIST_FILE": "Config/Widget-Info.plist", "GENERATE_INFOPLIST_FILE": "NO", "CODE_SIGN_ENTITLEMENTS": "Config/Widget.entitlements", "APPLICATION_EXTENSION_API_ONLY": "YES", "SKIP_INSTALL": "YES", "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"]})
        target_phases += [phase(name, "PBXResourcesBuildPhase", [widget_privacy])]
        product_type = "com.apple.product-type.app-extension"
    else:
        settings.update({"PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_IDENTIFIER)." + name.lower(), "GENERATE_INFOPLIST_FILE": "YES", "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks"]})
        deps = [dependency(name, "PushupClub")]
        if name == "PushupClubTests":
            settings.update({"TEST_HOST": "$(BUILT_PRODUCTS_DIR)/PushupClub.app/PushupClub", "BUNDLE_LOADER": "$(TEST_HOST)"})
            product_type = "com.apple.product-type.bundle.unit-test"
        else:
            settings["TEST_TARGET_NAME"] = "PushupClub"
            product_type = "com.apple.product-type.bundle.ui-testing"
    result = add("target:" + name, "PBXNativeTarget", buildConfigurationList=configuration_list(name, settings, base_config), buildPhases=target_phases, buildRules=[], dependencies=deps, name=name, packageProductDependencies=products, productName=name, productReference=product_refs[name], productType=product_type)
    assert result == targets[name]

products_group = group("Products", list(product_refs.values()))
main_group = group("Root", [group("PushupClub", app_files + resources), group("Widget", widget_files + [widget_privacy]), group("Tests", unit_files + ui_files), group("Config", config_files), file("PushupCore", "folder"), products_group])
project_settings = {"CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES", "SDKROOT": "iphoneos", "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator", "IPHONEOS_DEPLOYMENT_TARGET": "17.0", "SWIFT_VERSION": "5.0", "SWIFT_STRICT_CONCURRENCY": "minimal", "SWIFT_COMPILATION_MODE": "wholemodule", "ENABLE_USER_SCRIPT_SANDBOXING": "YES"}
assert add("project", "PBXProject", attributes={"BuildIndependentTargetsInParallel": "YES", "LastUpgradeCheck": "2620", "TargetAttributes": {target: {"CreatedOnToolsVersion": "26.2"} for target in targets.values()}}, buildConfigurationList=configuration_list("project", project_settings), compatibilityVersion="Xcode 15.0", developmentRegion="en", hasScannedForEncodings=0, knownRegions=["en", "Base"], mainGroup=main_group, packageReferences=[core_package, firebase, google_package], productRefGroup=products_group, projectDirPath="", projectRoot="", targets=list(targets.values())) == project_id
PROJECT.mkdir(exist_ok=True)
document = {"archiveVersion": 1, "classes": {}, "objectVersion": 60, "objects": dict(sorted(objects.items())), "rootObject": project_id}
(PROJECT / "project.pbxproj").write_text("// !$*UTF8*$!\n" + plist(document) + "\n")


def reference(parent, target):
    return ET.SubElement(parent, "BuildableReference", BuildableIdentifier="primary", BlueprintIdentifier=targets[target], BuildableName=target + (".app" if target == "PushupClub" else ".xctest"), BlueprintName=target, ReferencedContainer="container:PushupClub.xcodeproj")


scheme = ET.Element("Scheme", LastUpgradeVersion="2620", version="1.3")
build_action = ET.SubElement(scheme, "BuildAction", parallelizeBuildables="YES", buildImplicitDependencies="YES")
entries = ET.SubElement(build_action, "BuildActionEntries")
for target in ["PushupClub", "PushupClubTests", "PushupClubUITests"]:
    entry = ET.SubElement(entries, "BuildActionEntry", buildForTesting="YES", buildForRunning="YES" if target == "PushupClub" else "NO", buildForProfiling="YES" if target == "PushupClub" else "NO", buildForArchiving="YES" if target == "PushupClub" else "NO", buildForAnalyzing="YES")
    reference(entry, target)
test_action = ET.SubElement(scheme, "TestAction", buildConfiguration="Debug", selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB", selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB", shouldUseLaunchSchemeArgsEnv="YES")
testables = ET.SubElement(test_action, "Testables")
for target in ["PushupClubTests", "PushupClubUITests"]:
    reference(ET.SubElement(testables, "TestableReference", skipped="NO", parallelizable="NO"), target)
launch = ET.SubElement(scheme, "LaunchAction", buildConfiguration="Debug", selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB", selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB", launchStyle="0", useCustomWorkingDirectory="NO", ignoresPersistentStateOnLaunch="NO", debugDocumentVersioning="YES", debugServiceExtension="internal", allowLocationSimulation="YES")
reference(ET.SubElement(launch, "BuildableProductRunnable", runnableDebuggingMode="0"), "PushupClub")
profile = ET.SubElement(scheme, "ProfileAction", buildConfiguration="Release", shouldUseLaunchSchemeArgsEnv="YES", savedToolIdentifier="", useCustomWorkingDirectory="NO", debugDocumentVersioning="YES")
reference(ET.SubElement(profile, "BuildableProductRunnable", runnableDebuggingMode="0"), "PushupClub")
ET.SubElement(scheme, "AnalyzeAction", buildConfiguration="Debug")
ET.SubElement(scheme, "ArchiveAction", buildConfiguration="Release", revealArchiveInOrganizer="YES")
ET.indent(scheme)
scheme_dir = PROJECT / "xcshareddata/xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)
ET.ElementTree(scheme).write(scheme_dir / "PushupClub.xcscheme", encoding="UTF-8", xml_declaration=True)
print(f"Generated {PROJECT.name} with {len(app_files)} application Swift files and four targets.")
