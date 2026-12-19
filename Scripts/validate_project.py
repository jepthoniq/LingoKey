#!/usr/bin/env python3
"""Structural validator for the generated LingoKey.xcodeproj and its plists.

This does NOT compile anything: Xcode is not available in this environment.
It parses project.pbxproj with a small OpenStep-plist parser and verifies:

* every object reference resolves (no dangling or unreachable objects),
* every file reference in a group resolves to a real file on disk,
* each target's Sources/Resources phases contain exactly the expected files,
* the keyboard extension is embedded and the test target is hosted by the app,
* plists/entitlements are well-formed and consistent with each other,
* the shared scheme references real targets and the expected actions,
* the asset catalog and app icon are valid.

Exit code 0 means all checks passed. Run:

    python Scripts/validate_project.py
"""

from __future__ import annotations

import json
import plistlib
import struct
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PBXPROJ = ROOT / "LingoKey.xcodeproj" / "project.pbxproj"
SCHEME = ROOT / "LingoKey.xcodeproj" / "xcshareddata" / "xcschemes" / "LingoKey.xcscheme"

APP_GROUP_ID = "group.com.lingokey.app"
APP_BUNDLE = "com.lingokey.app"
KEYBOARD_BUNDLE = "com.lingokey.app.keyboard"
TESTS_BUNDLE = "com.lingokey.app.tests"

failures: list[str] = []
checks = 0


def check(condition: bool, message: str) -> None:
    global checks
    checks += 1
    if not condition:
        failures.append(message)


def expect_equal(actual: object, expected: object, message: str) -> None:
    check(actual == expected, f"{message}: expected {expected!r}, got {actual!r}")


# ---------------------------------------------------------------------------
# OpenStep plist parser
# ---------------------------------------------------------------------------

class ParseError(Exception):
    pass


def tokenize(text: str) -> list[tuple[str, str]]:
    tokens: list[tuple[str, str]] = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c.isspace():
            i += 1
            continue
        if text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j == -1 else j + 1
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            if j == -1:
                raise ParseError("Unterminated block comment")
            i = j + 2
            continue
        if c in "{}()=;,":
            tokens.append((c, c))
            i += 1
            continue
        if c == '"':
            j = i + 1
            buf: list[str] = []
            while j < n and text[j] != '"':
                if text[j] == "\\":
                    j += 1
                    if j >= n:
                        raise ParseError("Unterminated escape in string")
                    escape = text[j]
                    buf.append({"n": "\n", "t": "\t", "r": "\r"}.get(escape, escape))
                else:
                    buf.append(text[j])
                j += 1
            if j >= n:
                raise ParseError("Unterminated quoted string")
            tokens.append(("STR", "".join(buf)))
            i = j + 1
            continue
        j = i
        while (
            j < n
            and not text[j].isspace()
            and text[j] not in '{}()=;,"'
            and not text.startswith("//", j)
            and not text.startswith("/*", j)
        ):
            j += 1
        if j == i:
            raise ParseError(f"Unexpected character {text[i]!r} at {i}")
        tokens.append(("ATOM", text[i:j]))
        i = j
    return tokens


class Parser:
    def __init__(self, tokens: list[tuple[str, str]]):
        self.tokens = tokens
        self.pos = 0

    def peek(self) -> tuple[str, str] | None:
        return self.tokens[self.pos] if self.pos < len(self.tokens) else None

    def take(self) -> tuple[str, str]:
        token = self.peek()
        if token is None:
            raise ParseError("Unexpected end of input")
        self.pos += 1
        return token

    def expect(self, kind: str) -> str:
        token = self.take()
        if token[0] != kind:
            raise ParseError(f"Expected {kind!r}, got {token!r}")
        return token[1]

    def parse_value(self) -> object:
        token = self.peek()
        if token is None:
            raise ParseError("Unexpected end of input while parsing value")
        kind, value = token
        if kind == "{":
            return self.parse_dict()
        if kind == "(":
            return self.parse_list()
        if kind in ("STR", "ATOM"):
            self.take()
            return value
        raise ParseError(f"Unexpected token {token!r} while parsing value")

    def parse_dict(self) -> dict:
        self.expect("{")
        result: dict = {}
        while True:
            token = self.peek()
            if token is None:
                raise ParseError("Unterminated dictionary")
            if token[0] == "}":
                self.take()
                return result
            key_kind, key = self.take()
            if key_kind not in ("STR", "ATOM"):
                raise ParseError(f"Invalid dictionary key token {key_kind!r}")
            if self.peek() is None or self.peek()[0] != "=":
                raise ParseError(f"Expected '=' after key {key!r}")
            self.take()
            result[key] = self.parse_value()
            if self.peek() is None or self.peek()[0] != ";":
                raise ParseError(f"Expected ';' after value for {key!r}")
            self.take()

    def parse_list(self) -> list:
        self.expect("(")
        result: list = []
        while True:
            token = self.peek()
            if token is None:
                raise ParseError("Unterminated array")
            if token[0] == ")":
                self.take()
                return result
            result.append(self.parse_value())
            token = self.peek()
            if token is None:
                raise ParseError("Unterminated array after element")
            if token[0] == ",":
                self.take()
                continue
            if token[0] == ")":
                self.take()
                return result
            raise ParseError(f"Expected ',' or ')' in array, got {token!r}")


# ---------------------------------------------------------------------------
# Load and parse
# ---------------------------------------------------------------------------

def resolve_inside_root(base: Path, relative: str) -> Path | None:
    try:
        candidate = (base / relative).resolve()
        candidate.relative_to(ROOT.resolve())
        return candidate
    except (ValueError, OSError):
        return None


def main() -> int:
    check(PBXPROJ.is_file(), f"Missing {PBXPROJ}")
    check(SCHEME.is_file(), f"Missing {SCHEME}")
    if failures:
        print("\n".join(failures))
        return 1

    text = PBXPROJ.read_text(encoding="utf-8")
    check(text.startswith("// !$*UTF8*$!\n"), "pbxproj must start with the UTF-8 header comment")
    try:
        root = Parser(tokenize(text)).parse_value()
    except ParseError as error:
        print(f"FAIL: could not parse project.pbxproj: {error}")
        return 1
    check(isinstance(root, dict), "pbxproj root must be a dictionary")
    assert isinstance(root, dict)
    expect_equal(root.get("archiveVersion"), "1", "archiveVersion")
    expect_equal(root.get("objectVersion"), "56", "objectVersion")
    objects = root.get("objects")
    check(isinstance(objects, dict) and len(objects) > 0, "objects dictionary missing")
    assert isinstance(objects, dict)

    # Every 24-hex token used as a value must exist as an object.
    dangling: list[str] = []
    for identifier, obj in objects.items():
        check(isinstance(identifier, str) and len(identifier) == 24, f"Bad object id {identifier!r}")
        for value in flatten_values(obj):
            if isinstance(value, str) and len(value) == 24 and all(ch in "0123456789ABCDEF" for ch in value):
                if value not in objects:
                    dangling.append(f"{identifier} -> {value}")
    check(not dangling, f"Dangling object references: {dangling[:5]}")

    root_object_id = root.get("rootObject")
    check(root_object_id in objects, "rootObject does not exist")
    assert isinstance(root_object_id, str)
    project = objects[root_object_id]
    expect_equal(project.get("isa"), "PBXProject", "rootObject isa")
    main_group_id = project.get("mainGroup")
    product_group_id = project.get("productRefGroup")
    check(main_group_id in objects, "mainGroup missing")
    check(product_group_id in objects, "productRefGroup missing")

    # Reachability: every object must be reachable from the rootObject.
    reachable: set[str] = set()
    stack = [root_object_id]
    while stack:
        current = stack.pop()
        if current in reachable or current not in objects:
            continue
        reachable.add(current)
        for value in flatten_values(objects[current]):
            if isinstance(value, str) and value in objects:
                stack.append(value)
    unreachable = sorted(set(objects) - reachable)
    check(not unreachable, f"Unreachable objects: {unreachable[:5]}")

    # ------------------------------------------------------------------
    # Group tree -> disk resolution for file references
    # ------------------------------------------------------------------
    resolved_paths: dict[str, Path] = {}
    parent_group: dict[str, str] = {}
    visited_groups: set[str] = set()

    def walk_group(group_id: str, base: Path) -> None:
        if group_id in visited_groups:
            failures.append(f"Group {group_id} appears more than once in the group tree")
            return
        visited_groups.add(group_id)
        group = objects[group_id]
        group_path = group.get("path", "")
        new_base = base
        if group_path:
            next_base = resolve_inside_root(base, group_path)
            check(next_base is not None, f"Group path escapes project root: {group_path}")
            new_base = next_base if next_base is not None else base
        for child_id in group.get("children", []):
            check(child_id in objects, f"Group child {child_id} missing")
            if child_id not in objects:
                continue
            parent_group[child_id] = group_id
            child = objects[child_id]
            if child.get("isa") == "PBXGroup":
                walk_group(child_id, new_base)
            elif child.get("isa") == "PBXFileReference":
                source_tree = child.get("sourceTree", "<group>")
                child_path = child.get("path", "")
                if source_tree == "<group>":
                    target = resolve_inside_root(new_base, child_path)
                    if target is None:
                        failures.append(f"File reference escapes project root: {child_path}")
                    else:
                        resolved_paths[child_id] = target
                        check(target.exists(), f"File reference does not exist on disk: {target.relative_to(ROOT)}")
                elif source_tree == "BUILT_PRODUCTS_DIR":
                    check("includeInIndex" not in child or child.get("includeInIndex") == "0", f"Product reference {child_path} includeInIndex")
                else:
                    failures.append(f"Unexpected sourceTree {source_tree!r} for {child_path}")

    walk_group(main_group_id, ROOT)
    for file_id, ff in objects.items():
        if ff.get("isa") == "PBXFileReference" and ff.get("sourceTree") == "<group>":
            check(file_id in resolved_paths, f"File reference not in group tree: {ff.get('path')}")

    def rel(file_id: str) -> str:
        path = resolved_paths.get(file_id)
        if path is None:
            return f"<unresolved:{file_id}>"
        return path.relative_to(ROOT.resolve()).as_posix()

    # ------------------------------------------------------------------
    # Targets
    # ------------------------------------------------------------------
    targets_by_name: dict[str, dict] = {}
    for identifier, obj in objects.items():
        if obj.get("isa") == "PBXNativeTarget":
            targets_by_name[obj["name"]] = {"id": identifier, **obj}
    expect_equal(sorted(targets_by_name), ["LingoKey", "LingoKeyKeyboard", "LingoKeyTests"], "native targets")

    app = targets_by_name.get("LingoKey", {})
    keyboard = targets_by_name.get("LingoKeyKeyboard", {})
    tests = targets_by_name.get("LingoKeyTests", {})
    expect_equal(app.get("productType"), "com.apple.product-type.application", "app productType")
    expect_equal(keyboard.get("productType"), "com.apple.product-type.app-extension", "keyboard productType")
    expect_equal(tests.get("productType"), "com.apple.product-type.bundle.unit-test", "tests productType")
    expect_equal(project.get("targets"), [app.get("id"), keyboard.get("id"), tests.get("id")], "project targets order")

    def config_settings(target: dict, name: str) -> dict:
        config_list = objects[target.get("buildConfigurationList", "")]
        configs = config_list.get("buildConfigurations", [])
        expect_equal(len(configs), 2, f"{target.get('name')} configuration count")
        for config_id in configs:
            config = objects[config_id]
            if config.get("name") == name:
                return config.get("buildSettings", {})
        return {}

    project_configs = objects[project["buildConfigurationList"]]
    project_debug = {}
    project_release = {}
    for config_id in project_configs.get("buildConfigurations", []):
        config = objects[config_id]
        if config.get("name") == "Debug":
            project_debug = config.get("buildSettings", {})
        if config.get("name") == "Release":
            project_release = config.get("buildSettings", {})

    expect_equal(project_debug.get("ENABLE_TESTABILITY"), "YES", "Debug ENABLE_TESTABILITY")
    for settings, label in ((project_debug, "Debug"), (project_release, "Release")):
        expect_equal(settings.get("IPHONEOS_DEPLOYMENT_TARGET"), "18.0", f"project {label} deployment target")
        expect_equal(settings.get("SWIFT_VERSION"), "5.0", f"project {label} Swift version")
        expect_equal(settings.get("SDKROOT"), "iphoneos", f"project {label} SDKROOT")

    def build_phase_files(target: dict, isa: str) -> list[str]:
        collected: list[str] = []
        for phase_id in target.get("buildPhases", []):
            phase = objects[phase_id]
            if phase.get("isa") != isa:
                continue
            for build_file_id in phase.get("files", []):
                build_file = objects[build_file_id]
                expect_equal(build_file.get("isa"), "PBXBuildFile", f"{target.get('name')} build file isa")
                file_ref = build_file.get("fileRef")
                if file_ref not in resolved_paths:
                    failures.append(f"{target.get('name')} {isa} references unresolved file {file_ref}")
                    continue
                collected.append(rel(file_ref))
        return collected

    app_sources = build_phase_files(app, "PBXSourcesBuildPhase")
    keyboard_sources = build_phase_files(keyboard, "PBXSourcesBuildPhase")
    test_sources = build_phase_files(tests, "PBXSourcesBuildPhase")
    app_resources = build_phase_files(app, "PBXResourcesBuildPhase")
    keyboard_resources = build_phase_files(keyboard, "PBXResourcesBuildPhase")
    test_resources = build_phase_files(tests, "PBXResourcesBuildPhase")

    # Expected membership computed independently from disk.
    all_swift = sorted(p.relative_to(ROOT).as_posix() for p in ROOT.rglob("*.swift"))
    shared_core = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "Shared" / "Core").rglob("*.swift"))
    shared_ios = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "Shared" / "iOS").glob("*.swift"))
    top_app = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "LingoKey").glob("*.swift"))
    keyboard_only = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "LingoKeyKeyboard").glob("*.swift"))
    test_swift = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "LingoKeyTests").rglob("*.swift"))
    keyboard_ios = [
        "Shared/iOS/AppStorageLocation.swift",
        "Shared/iOS/SharedPreferences.swift",
        "Shared/iOS/NaturalLanguageDetector.swift",
    ]

    expect_equal(sorted(app_sources), sorted(top_app + shared_core + shared_ios), "app target sources")
    expect_equal(sorted(keyboard_sources), sorted(keyboard_only + shared_core + keyboard_ios), "keyboard target sources")
    # The test bundle also compiles two keyboard-only UIKit files so the wheel
    # picker layout can be asserted on the Simulator.
    test_support_sources = [
        "LingoKeyKeyboard/KeyboardTheme.swift",
        "LingoKeyKeyboard/KeyboardWheelColumnView.swift",
    ]
    expect_equal(sorted(test_sources), sorted(test_swift + test_support_sources), "test target sources")
    expect_equal(
        sorted(app_resources),
        ["LingoKey/Assets.xcassets", "LingoKey/PrivacyInfo.xcprivacy", "Shared/Core/Resources/phrasebook.json"],
        "app resources",
    )
    expect_equal(
        sorted(keyboard_resources),
        [
            "LingoKeyKeyboard/Assets.xcassets",
            "LingoKeyKeyboard/PrivacyInfo.xcprivacy",
            "Shared/Core/Resources/phrasebook.json",
        ],
        "keyboard resources",
    )
    expect_equal(sorted(test_resources), [], "test resources")

    # Files that must exist on disk and be accounted for by at least one target.
    covered = set(app_sources) | set(keyboard_sources) | set(test_sources)
    for rel_path in all_swift:
        if rel_path.startswith(("LingoKey/", "LingoKeyKeyboard/", "LingoKeyTests/", "Shared/")):
            check(rel_path in covered, f"Swift file on disk is not compiled by any target: {rel_path}")
    for rel_path in test_swift:
        check(rel_path not in app_sources and rel_path not in keyboard_sources, f"Test file compiled into an app target: {rel_path}")
    for forbidden in ("Shared/iOS/SystemTranslationEngine.swift", "Shared/iOS/SystemTranslationCoordinator.swift"):
        check(forbidden not in keyboard_sources, f"{forbidden} must never be compiled into the keyboard extension")
        check(forbidden in app_sources, f"{forbidden} must be compiled into the host app")
    for plist_name in ("Info.plist", "LingoKey.entitlements", "LingoKeyKeyboard.entitlements"):
        for phase_files in (app_sources, app_resources, keyboard_sources, keyboard_resources, test_sources, test_resources):
            check(
                not any(f.endswith(plist_name) for f in phase_files),
                f"{plist_name} must not be in a build phase",
            )

    # No duplicate build-file memberships inside one target/phase.
    for label, files in (
        ("app sources", app_sources),
        ("keyboard sources", keyboard_sources),
        ("test sources", test_sources),
        ("app resources", app_resources),
        ("keyboard resources", keyboard_resources),
    ):
        expect_equal(len(files), len(set(files)), f"{label} contain duplicates")

    # Embed phase.
    embed_phases = [objects[p] for p in app.get("buildPhases", []) if objects[p].get("isa") == "PBXCopyFilesBuildPhase"]
    expect_equal(len(embed_phases), 1, "app embed copy phase count")
    if embed_phases:
        embed = embed_phases[0]
        expect_equal(embed.get("dstSubfolderSpec"), "13", "embed dstSubfolderSpec (PlugIns)")
        embed_file_ids = embed.get("files", [])
        expect_equal(len(embed_file_ids), 1, "embed phase file count")
        if embed_file_ids:
            embed_file = objects[embed_file_ids[0]]
            expect_equal(embed_file.get("fileRef"), keyboard.get("productReference"), "embedded product reference")
            check("RemoveHeadersOnCopy" in embed_file.get("settings", {}).get("ATTRIBUTES", []), "embed attributes")

    # Dependencies.
    def dependency_targets(target: dict) -> list[str]:
        names = []
        for dep_id in target.get("dependencies", []):
            dep = objects[dep_id]
            expect_equal(dep.get("isa"), "PBXTargetDependency", "dependency isa")
            proxy = objects.get(dep.get("targetProxy"), {})
            expect_equal(proxy.get("isa"), "PBXContainerItemProxy", "proxy isa")
            expect_equal(proxy.get("containerPortal"), root_object_id, "proxy containerPortal")
            target_id = dep.get("target")
            if target_id in objects:
                names.append(objects[target_id].get("name"))
            else:
                failures.append(f"dependency references unknown target {target_id}")
        return sorted(names)

    expect_equal(dependency_targets(app), ["LingoKeyKeyboard"], "app dependencies")
    expect_equal(dependency_targets(keyboard), [], "keyboard dependencies")
    expect_equal(dependency_targets(tests), ["LingoKey"], "test dependencies")

    # Build settings.
    for name in ("Debug", "Release"):
        app_settings = config_settings(app, name)
        keyboard_settings = config_settings(keyboard, name)
        test_settings = config_settings(tests, name)
        expect_equal(app_settings.get("PRODUCT_BUNDLE_IDENTIFIER"), APP_BUNDLE, f"app {name} bundle id")
        expect_equal(keyboard_settings.get("PRODUCT_BUNDLE_IDENTIFIER"), KEYBOARD_BUNDLE, f"keyboard {name} bundle id")
        expect_equal(test_settings.get("PRODUCT_BUNDLE_IDENTIFIER"), TESTS_BUNDLE, f"tests {name} bundle id")
        expect_equal(app_settings.get("PRODUCT_NAME"), "$(TARGET_NAME)", f"app {name} PRODUCT_NAME")
        expect_equal(app_settings.get("SWIFT_VERSION"), "5.0", f"app {name} SWIFT_VERSION")
        expect_equal(keyboard_settings.get("SWIFT_VERSION"), "5.0", f"keyboard {name} SWIFT_VERSION")
        expect_equal(keyboard_settings.get("APPLICATION_EXTENSION_API_ONLY"), "YES", f"keyboard {name} extension-only API")
        expect_equal(keyboard_settings.get("SKIP_INSTALL"), "YES", f"keyboard {name} SKIP_INSTALL")
        expect_equal(app_settings.get("INFOPLIST_FILE"), "LingoKey/Info.plist", f"app {name} Info.plist path")
        expect_equal(keyboard_settings.get("INFOPLIST_FILE"), "LingoKeyKeyboard/Info.plist", f"keyboard {name} Info.plist path")
        expect_equal(app_settings.get("CODE_SIGN_ENTITLEMENTS"), "LingoKey/LingoKey.entitlements", f"app {name} entitlements")
        expect_equal(keyboard_settings.get("CODE_SIGN_ENTITLEMENTS"), "LingoKeyKeyboard/LingoKeyKeyboard.entitlements", f"keyboard {name} entitlements")
        expect_equal(app_settings.get("MARKETING_VERSION"), "1.0.0", f"app {name} marketing version")
        expect_equal(app_settings.get("CURRENT_PROJECT_VERSION"), "1", f"app {name} build number")
        expect_equal(app_settings.get("ASSETCATALOG_COMPILER_APPICON_NAME"), "AppIcon", f"app {name} app icon")
        expect_equal(test_settings.get("BUNDLE_LOADER"), "$(TEST_HOST)", f"tests {name} BUNDLE_LOADER")
        expect_equal(
            test_settings.get("TEST_HOST"),
            "$(BUILT_PRODUCTS_DIR)/LingoKey.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/LingoKey",
            f"tests {name} TEST_HOST",
        )
        expect_equal(app_settings.get("TARGETED_DEVICE_FAMILY"), "1,2", f"app {name} device family")
        check((ROOT / app_settings.get("INFOPLIST_FILE", "")).is_file(), f"app {name} Info.plist exists")
        check((ROOT / app_settings.get("CODE_SIGN_ENTITLEMENTS", "")).is_file(), f"app {name} entitlements exist")
        check((ROOT / keyboard_settings.get("INFOPLIST_FILE", "")).is_file(), f"keyboard {name} Info.plist exists")
        check((ROOT / keyboard_settings.get("CODE_SIGN_ENTITLEMENTS", "")).is_file(), f"keyboard {name} entitlements exist")

    # Shell scripts must not be needed: no PBXShellScriptBuildPhase is generated.
    check(not any(obj.get("isa") == "PBXShellScriptBuildPhase" for obj in objects.values()), "no shell script phases expected")

    # ------------------------------------------------------------------
    # Info.plist / entitlements consistency
    # ------------------------------------------------------------------
    def load_plist(rel_path: str) -> dict:
        path = ROOT / rel_path
        try:
            with path.open("rb") as handle:
                data = plistlib.load(handle)
            check(isinstance(data, dict), f"{rel_path} root must be a dict")
            return data if isinstance(data, dict) else {}
        except Exception as error:  # noqa: BLE001 - report any parse failure
            failures.append(f"Could not parse {rel_path}: {error}")
            return {}

    app_info = load_plist("LingoKey/Info.plist")
    keyboard_info = load_plist("LingoKeyKeyboard/Info.plist")
    app_entitlements = load_plist("LingoKey/LingoKey.entitlements")
    keyboard_entitlements = load_plist("LingoKeyKeyboard/LingoKeyKeyboard.entitlements")

    expect_equal(app_info.get("CFBundleIdentifier"), "$(PRODUCT_BUNDLE_IDENTIFIER)", "app Info.plist bundle identifier")
    expect_equal(app_info.get("CFBundlePackageType"), "APPL", "app Info.plist package type")
    expect_equal(app_info.get("CFBundleExecutable"), "$(EXECUTABLE_NAME)", "app Info.plist executable")
    check(app_info.get("LSRequiresIPhoneOS") is True, "app Info.plist LSRequiresIPhoneOS")
    check("NSExtension" not in app_info, "app Info.plist must not declare an extension")
    check("UILaunchScreen" in app_info, "app Info.plist UILaunchScreen")

    expect_equal(keyboard_info.get("CFBundleIdentifier"), "$(PRODUCT_BUNDLE_IDENTIFIER)", "keyboard Info.plist bundle identifier")
    expect_equal(keyboard_info.get("CFBundlePackageType"), "XPC!", "keyboard Info.plist package type")
    extension = keyboard_info.get("NSExtension", {})
    expect_equal(extension.get("NSExtensionPointIdentifier"), "com.apple.keyboard-service", "keyboard extension point")
    expect_equal(
        extension.get("NSExtensionPrincipalClass"),
        "$(PRODUCT_MODULE_NAME).KeyboardViewController",
        "keyboard principal class",
    )
    attributes = extension.get("NSExtensionAttributes", {})
    check(attributes.get("RequestsOpenAccess") is True, "keyboard RequestsOpenAccess must be true")
    check(attributes.get("IsASCIICapable") is True, "keyboard IsASCIICapable must be true (it has an English ASCII layout)")
    check("NSExtensionMainStoryboard" not in extension, "keyboard is storyboard-free")
    keyboard_module = keyboard.get("productName", "")
    check(keyboard_module == "LingoKeyKeyboard", "keyboard PRODUCT_MODULE_NAME matches principal class prefix")

    for label, entitlements in (("app", app_entitlements), ("keyboard", keyboard_entitlements)):
        expect_equal(
            entitlements.get("com.apple.security.application-groups"),
            [APP_GROUP_ID],
            f"{label} App Group entitlement",
        )

    # Privacy manifests must be present in both bundles and keep the same
    # honest "no tracking / no collected data" declarations.
    for rel_path in ("LingoKey/PrivacyInfo.xcprivacy", "LingoKeyKeyboard/PrivacyInfo.xcprivacy"):
        manifest = load_plist(rel_path)
        check(manifest.get("NSPrivacyTracking") is False, f"{rel_path}: NSPrivacyTracking must be false")
        expect_equal(manifest.get("NSPrivacyTrackingDomains"), [], f"{rel_path}: tracking domains")
        expect_equal(manifest.get("NSPrivacyCollectedDataTypes"), [], f"{rel_path}: collected data types")
        accessed = {
            entry.get("NSPrivacyAccessedAPIType"): set(entry.get("NSPrivacyAccessedAPITypeReasons", []))
            for entry in manifest.get("NSPrivacyAccessedAPITypes", [])
            if isinstance(entry, dict)
        }
        check(
            "NSPrivacyAccessedAPICategoryUserDefaults" in accessed,
            f"{rel_path}: must declare UserDefaults required-reason API",
        )
        check(
            "1C8F.1" in accessed.get("NSPrivacyAccessedAPICategoryUserDefaults", set()),
            f"{rel_path}: App Group UserDefaults reason 1C8F.1",
        )
        check(
            "C617.1" in accessed.get("NSPrivacyAccessedAPICategoryFileTimestamp", set()),
            f"{rel_path}: container file metadata reason C617.1",
        )

    storage_source = (ROOT / "Shared" / "iOS" / "AppStorageLocation.swift").read_text(encoding="utf-8")
    check(f'"{APP_GROUP_ID}"' in storage_source, "AppStorageLocation must use the same App Group identifier")
    preferences_source = (ROOT / "Shared" / "iOS" / "SharedPreferences.swift").read_text(encoding="utf-8")
    check("AppStorageLocation.appGroupIdentifier" in preferences_source, "SharedPreferences must use AppStorageLocation")

    # ------------------------------------------------------------------
    # Scheme
    # ------------------------------------------------------------------
    try:
        scheme_tree = ET.parse(SCHEME)
        scheme_root = scheme_tree.getroot()
        expect_equal(scheme_root.tag, "Scheme", "scheme root tag")
        target_ids = {app.get("id"), keyboard.get("id"), tests.get("id")}
        identifiers = [
            element.attrib.get("BlueprintIdentifier")
            for element in scheme_root.iter("BuildableReference")
        ]
        for identifier in identifiers:
            check(identifier in target_ids, f"scheme references unknown target {identifier}")
        test_refs = [
            element.attrib.get("BlueprintIdentifier")
            for element in scheme_root.findall("./TestAction/Testables/TestableReference/BuildableReference")
        ]
        expect_equal(test_refs, [tests.get("id")], "scheme testables")
        launch_refs = [
            element.attrib.get("BlueprintIdentifier")
            for element in scheme_root.findall("./LaunchAction/BuildableProductRunnable/BuildableReference")
        ]
        expect_equal(launch_refs, [app.get("id")], "scheme launch target")
        build_refs = [
            element.attrib.get("BlueprintIdentifier")
            for element in scheme_root.findall("./BuildAction/BuildActionEntries/BuildActionEntry/BuildableReference")
        ]
        expect_equal(build_refs, [app.get("id"), keyboard.get("id")], "scheme build entries")
        for element in scheme_root.iter("BuildableReference"):
            expect_equal(element.attrib.get("ReferencedContainer"), "container:LingoKey.xcodeproj", "scheme container")
    except ET.ParseError as error:
        failures.append(f"Scheme XML is not well-formed: {error}")

    # ------------------------------------------------------------------
    # Assets
    # ------------------------------------------------------------------
    def load_json(rel_path: str) -> dict:
        try:
            return json.loads((ROOT / rel_path).read_text(encoding="utf-8"))
        except Exception as error:  # noqa: BLE001
            failures.append(f"Could not parse {rel_path}: {error}")
            return {}

    assets_contents = load_json("LingoKey/Assets.xcassets/Contents.json")
    check("info" in assets_contents, "Assets.xcassets Contents.json has info")
    accent = load_json("LingoKey/Assets.xcassets/AccentColor.colorset/Contents.json")
    check(any("color" in entry for entry in accent.get("colors", [])), "AccentColor colorset defines a color")
    icon_set = load_json("LingoKey/Assets.xcassets/AppIcon.appiconset/Contents.json")
    images = icon_set.get("images", [])
    expect_equal(len(images), 1, "AppIcon single-size image entry")
    if images:
        expect_equal(images[0].get("size"), "1024x1024", "AppIcon size entry")
        icon_path = ROOT / "LingoKey" / "Assets.xcassets" / "AppIcon.appiconset" / images[0].get("filename", "")
        check(icon_path.is_file(), f"App icon file missing: {icon_path.name}")
        if icon_path.is_file():
            data = icon_path.read_bytes()
            check(data[:8] == b"\x89PNG\r\n\x1a\n", "App icon is a PNG")
            if data[:8] == b"\x89PNG\r\n\x1a\n":
                width, height = struct.unpack(">II", data[16:24])
                bit_depth, color_type = data[24], data[25]
                expect_equal((width, height), (1024, 1024), "App icon dimensions")
                expect_equal(bit_depth, 8, "App icon bit depth")
                expect_equal(color_type, 2, "App icon color type (RGB, no alpha)")

    # ------------------------------------------------------------------
    # Report
    # ------------------------------------------------------------------
    print(f"Validated {checks} checks on {PBXPROJ.relative_to(ROOT)} and related files.")
    print(f"Objects: {len(objects)} (reachable: {len(reachable)})")
    print(
        "Sources: app={} keyboard={} tests={}; resources: app={} keyboard={}; embed={}".format(
            len(app_sources), len(keyboard_sources), len(test_sources),
            len(app_resources), len(keyboard_resources), len(embed_phases),
        )
    )
    if failures:
        print(f"FAILED ({len(failures)}):")
        for failure in failures:
            print(f"  - {failure}")
        return 1
    print("All structural checks passed.")
    return 0


def flatten_values(value: object) -> list[object]:
    result: list[object] = []
    if isinstance(value, dict):
        for nested in value.values():
            result.extend(flatten_values(nested))
    elif isinstance(value, list):
        for nested in value:
            result.extend(flatten_values(nested))
    else:
        result.append(value)
    return result


if __name__ == "__main__":
    sys.exit(main())
