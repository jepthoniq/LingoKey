#!/usr/bin/env python3
"""Generates LingoKey.xcodeproj (project.pbxproj + shared scheme) from source.

The project is generated rather than hand-maintained so every Swift file on
disk is guaranteed to be a member of the correct target(s). Deterministic IDs
keep regenerated projects diff-friendly. Run from anywhere:

    python Scripts/generate_xcodeproj.py

Targets created
---------------
* LingoKey          (iOS application, com.lingokey.app)
* LingoKeyKeyboard  (keyboard extension, com.lingokey.app.keyboard, embedded)
* LingoKeyTests     (unit-test bundle hosted by LingoKey)

Requires Python 3.9+ and no third-party packages.
"""

from __future__ import annotations

import hashlib
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "LingoKey"
PROJECT_DIR = ROOT / f"{PROJECT_NAME}.xcodeproj"
PBXPROJ_PATH = PROJECT_DIR / "project.pbxproj"
SCHEME_PATH = PROJECT_DIR / "xcshareddata" / "xcschemes" / f"{PROJECT_NAME}.xcscheme"

DEPLOYMENT_TARGET = "18.0"
SWIFT_VERSION = "5.0"
MARKETING_VERSION = "1.0.0"
PROJECT_VERSION = "1"

APP_BUNDLE_ID = "com.lingokey.app"
KEYBOARD_BUNDLE_ID = "com.lingokey.app.keyboard"
TESTS_BUNDLE_ID = "com.lingokey.app.tests"
TEAM_ID = ""

APP_PRODUCT = "LingoKey.app"
KEYBOARD_PRODUCT = "LingoKeyKeyboard.appex"
TESTS_PRODUCT = "LingoKeyTests.xctest"


def uid(key: str) -> str:
    """Deterministic 24-character uppercase hex identifier."""
    return hashlib.sha1(key.encode("utf-8")).hexdigest()[:24].upper()


# ---------------------------------------------------------------------------
# Source discovery
# ---------------------------------------------------------------------------

def swift_files(relative_dir: str) -> list[str]:
    directory = ROOT / relative_dir
    if not directory.is_dir():
        raise SystemExit(f"Missing source directory: {relative_dir}")
    return sorted(
        f"{relative_dir}/{path.name}"
        for path in directory.iterdir()
        if path.is_file() and path.suffix == ".swift" and not path.name.startswith(".")
    )


CORE_DIRS = [
    "Shared/Core/Models",
    "Shared/Core/Persistence",
    "Shared/Core/Translation",
    "Shared/Core/Utilities",
]

APP_SOURCES = (
    swift_files("LingoKey")
    + [f for directory in CORE_DIRS for f in swift_files(directory)]
    + swift_files("Shared/iOS")
)

KEYBOARD_SHARED_IOS = [
    "Shared/iOS/AppStorageLocation.swift",
    "Shared/iOS/SharedPreferences.swift",
    "Shared/iOS/NaturalLanguageDetector.swift",
]
KEYBOARD_SOURCES = (
    swift_files("LingoKeyKeyboard")
    + [f for directory in CORE_DIRS for f in swift_files(directory)]
    + KEYBOARD_SHARED_IOS
)

TEST_SOURCES = (
    swift_files("LingoKeyTests/Core")
    + swift_files("LingoKeyTests/iOS")
    # Keyboard-only views compiled into the test bundle so their UIKit layout
    # can be asserted on the Simulator without depending on the extension.
    + [
        "LingoKeyKeyboard/KeyboardTheme.swift",
        "LingoKeyKeyboard/KeyboardWheelColumnView.swift",
    ]
)

APP_RESOURCES = [
    "LingoKey/Assets.xcassets",
    "LingoKey/PrivacyInfo.xcprivacy",
    "Shared/Core/Resources/phrasebook.json",
]
KEYBOARD_RESOURCES = [
    "LingoKeyKeyboard/Assets.xcassets",
    "LingoKeyKeyboard/PrivacyInfo.xcprivacy",
    "Shared/Core/Resources/phrasebook.json",
]
TEST_RESOURCES: list[str] = []

# Files shown in the navigator but not compiled into any phase.
NAVIGATOR_ONLY = [
    "LingoKey/Info.plist",
    "LingoKey/LingoKey.entitlements",
    "LingoKeyKeyboard/Info.plist",
    "LingoKeyKeyboard/LingoKeyKeyboard.entitlements",
    "Package.swift",
]

ALL_REAL_FILES = sorted(
    set(
        APP_SOURCES
        + KEYBOARD_SOURCES
        + TEST_SOURCES
        + APP_RESOURCES
        + KEYBOARD_RESOURCES
        + NAVIGATOR_ONLY
    )
)

for required in (
    "LingoKey/Info.plist",
    "LingoKey/LingoKey.entitlements",
    "LingoKey/PrivacyInfo.xcprivacy",
    "LingoKeyKeyboard/Info.plist",
    "LingoKeyKeyboard/LingoKeyKeyboard.entitlements",
    "LingoKeyKeyboard/PrivacyInfo.xcprivacy",
    "LingoKeyKeyboard/Assets.xcassets",
    "LingoKey/Assets.xcassets",
    "Shared/Core/Resources/phrasebook.json",
):
    if not (ROOT / required).exists():
        raise SystemExit(f"Required project input is missing: {required}")

# Guard against accidentally compiling the same Swift file twice in a target.
for name, sources in (
    ("LingoKey", APP_SOURCES),
    ("LingoKeyKeyboard", KEYBOARD_SOURCES),
    ("LingoKeyTests", TEST_SOURCES),
):
    duplicates = sorted({f for f in sources if sources.count(f) > 1})
    if duplicates:
        raise SystemExit(f"Duplicate sources in {name}: {duplicates}")

# ---------------------------------------------------------------------------
# PBX object ids
# ---------------------------------------------------------------------------

PROJECT_ID = uid("project")
MAIN_GROUP_ID = uid("group:main")
PRODUCTS_GROUP_ID = uid("group:Products")

APP_TARGET_ID = uid("target:LingoKey")
KEYBOARD_TARGET_ID = uid("target:LingoKeyKeyboard")
TESTS_TARGET_ID = uid("target:LingoKeyTests")

APP_PRODUCT_REF = uid("product:LingoKey.app")
KEYBOARD_PRODUCT_REF = uid("product:LingoKeyKeyboard.appex")
TESTS_PRODUCT_REF = uid("product:LingoKeyTests.xctest")

APP_SOURCES_PHASE = uid("phase:app:sources")
APP_FRAMEWORKS_PHASE = uid("phase:app:frameworks")
APP_RESOURCES_PHASE = uid("phase:app:resources")
APP_EMBED_PHASE = uid("phase:app:embed")

KEYBOARD_SOURCES_PHASE = uid("phase:keyboard:sources")
KEYBOARD_FRAMEWORKS_PHASE = uid("phase:keyboard:frameworks")
KEYBOARD_RESOURCES_PHASE = uid("phase:keyboard:resources")

TESTS_SOURCES_PHASE = uid("phase:tests:sources")
TESTS_FRAMEWORKS_PHASE = uid("phase:tests:frameworks")
TESTS_RESOURCES_PHASE = uid("phase:tests:resources")

KEYBOARD_DEPENDENCY_ID = uid("dependency:app->keyboard")
KEYBOARD_PROXY_ID = uid("proxy:app->keyboard")
TESTS_DEPENDENCY_ID = uid("dependency:tests->app")
TESTS_PROXY_ID = uid("proxy:tests->app")


def file_ref_id(relpath: str) -> str:
    return uid("fileref:" + relpath)


def build_file_id(target: str, phase: str, relpath: str) -> str:
    return uid(f"buildfile:{target}:{phase}:{relpath}")


def group_id(relpath: str) -> str:
    return uid("group:" + relpath)


def config_id(owner: str, name: str) -> str:
    return uid(f"config:{owner}:{name}")


def config_list_id(owner: str) -> str:
    return uid(f"configlist:{owner}")


# ---------------------------------------------------------------------------
# OpenStep plist serialisation (the format used by .pbxproj)
# ---------------------------------------------------------------------------

_SAFE_ATOM = re.compile(r"^[A-Za-z0-9_./$]+$")


def atom(value: object) -> str:
    text = str(value)
    if text and _SAFE_ATOM.match(text):
        return text
    escaped = (
        text.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\t", "\\t")
    )
    return f'"{escaped}"'


def ref(identifier: str, comment: str) -> dict:
    """An id reference carrying a trailing comment used by the serializer."""
    return {"__ref__": identifier, "__comment__": comment}


# ---------------------------------------------------------------------------
# Build settings
# ---------------------------------------------------------------------------

def project_settings(debug: bool) -> dict:
    settings = {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
        "CLANG_ANALYZER_NONNULL": "YES",
        "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
        "CLANG_CXX_LANGUAGE_STANDARD": "gnu++20",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "CLANG_ENABLE_OBJC_WEAK": "YES",
        "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
        "CLANG_WARN_BOOL_CONVERSION": "YES",
        "CLANG_WARN_COMMA": "YES",
        "CLANG_WARN_CONSTANT_CONVERSION": "YES",
        "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
        "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
        "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
        "CLANG_WARN_EMPTY_BODY": "YES",
        "CLANG_WARN_ENUM_CONVERSION": "YES",
        "CLANG_WARN_INFINITE_RECURSION": "YES",
        "CLANG_WARN_INT_CONVERSION": "YES",
        "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
        "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
        "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
        "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
        "CLANG_WARN_STRICT_PROTOTYPES": "YES",
        "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
        "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
        "CLANG_WARN_UNREACHABLE_CODE": "YES",
        "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
        "COPY_PHASE_STRIP": "NO",
        "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
        "GCC_C_LANGUAGE_STANDARD": "gnu17",
        "GCC_NO_COMMON_BLOCKS": "YES",
        "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
        "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
        "GCC_WARN_UNDECLARED_SELECTOR": "YES",
        "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
        "GCC_WARN_UNUSED_FUNCTION": "YES",
        "GCC_WARN_UNUSED_VARIABLE": "YES",
        "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
        "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
        "MTL_FAST_MATH": "YES",
        "SDKROOT": "iphoneos",
        "SWIFT_VERSION": SWIFT_VERSION,
    }
    if debug:
        settings.update(
            {
                "DEBUG_INFORMATION_FORMAT": "dwarf",
                "ENABLE_TESTABILITY": "YES",
                "GCC_DYNAMIC_NO_PIC": "NO",
                "GCC_OPTIMIZATION_LEVEL": "0",
                "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
                "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
                "ONLY_ACTIVE_ARCH": "YES",
                "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
                "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
            }
        )
    else:
        settings.update(
            {
                "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
                "ENABLE_NS_ASSERTIONS": "NO",
                "MTL_ENABLE_DEBUG_INFO": "NO",
                "SWIFT_COMPILATION_MODE": "wholemodule",
                "SWIFT_OPTIMIZATION_LEVEL": "-O",
                "VALIDATE_PRODUCT": "YES",
            }
        )
    return settings


def app_settings(debug: bool) -> dict:
    settings = {
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "CODE_SIGN_ENTITLEMENTS": "LingoKey/LingoKey.entitlements",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": PROJECT_VERSION,
        "DEVELOPMENT_TEAM": TEAM_ID,
        "GENERATE_INFOPLIST_FILE": "NO",
        "INFOPLIST_FILE": "LingoKey/Info.plist",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
        "MARKETING_VERSION": MARKETING_VERSION,
        "PRODUCT_BUNDLE_IDENTIFIER": APP_BUNDLE_ID,
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SWIFT_EMIT_LOC_STRINGS": "YES",
        "SWIFT_VERSION": SWIFT_VERSION,
        "TARGETED_DEVICE_FAMILY": "1,2",
    }
    if debug:
        settings["ENABLE_PREVIEWS"] = "YES"
    return settings


def keyboard_settings(debug: bool) -> dict:
    return {
        "APPLICATION_EXTENSION_API_ONLY": "YES",
        "CODE_SIGN_ENTITLEMENTS": "LingoKeyKeyboard/LingoKeyKeyboard.entitlements",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": PROJECT_VERSION,
        "DEVELOPMENT_TEAM": TEAM_ID,
        "GENERATE_INFOPLIST_FILE": "NO",
        "INFOPLIST_FILE": "LingoKeyKeyboard/Info.plist",
        "LD_RUNPATH_SEARCH_PATHS": [
            "$(inherited)",
            "@executable_path/Frameworks",
            "@executable_path/../../Frameworks",
        ],
        "MARKETING_VERSION": MARKETING_VERSION,
        "PRODUCT_BUNDLE_IDENTIFIER": KEYBOARD_BUNDLE_ID,
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SKIP_INSTALL": "YES",
        "SWIFT_EMIT_LOC_STRINGS": "YES",
        "SWIFT_VERSION": SWIFT_VERSION,
        "TARGETED_DEVICE_FAMILY": "1,2",
    }


def tests_settings(debug: bool) -> dict:
    return {
        "BUNDLE_LOADER": "$(TEST_HOST)",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": PROJECT_VERSION,
        "DEVELOPMENT_TEAM": TEAM_ID,
        "GENERATE_INFOPLIST_FILE": "YES",
        "MARKETING_VERSION": MARKETING_VERSION,
        "PRODUCT_BUNDLE_IDENTIFIER": TESTS_BUNDLE_ID,
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SWIFT_EMIT_LOC_STRINGS": "NO",
        "SWIFT_VERSION": SWIFT_VERSION,
        "TARGETED_DEVICE_FAMILY": "1,2",
        "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/LingoKey.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/LingoKey",
    }


# ---------------------------------------------------------------------------
# Serializer with comment support for object references
# ---------------------------------------------------------------------------

def serialize_pbx(value: object, level: int = 0) -> str:
    if isinstance(value, dict) and "__ref__" in value:
        comment = value.get("__comment__")
        return f"{value['__ref__']} /* {comment} */" if comment else value["__ref__"]
    indent = "\t" * level
    if isinstance(value, dict):
        if not value:
            return "{}"
        lines = ["{"]
        for key, nested in value.items():
            lines.append(f"{indent}\t{atom(key)} = {serialize_pbx(nested, level + 1)};")
        lines.append(indent + "}")
        return "\n".join(lines)
    if isinstance(value, list):
        if not value:
            return "()"
        lines = ["("]
        for nested in value:
            lines.append(f"{indent}\t{serialize_pbx(nested, level + 1)},")
        lines.append(indent + ")")
        return "\n".join(lines)
    return atom(value)


# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------

objects: dict[str, dict] = {}
comments: dict[str, str] = {}


def add_object(identifier: str, isa: str, comment: str, fields: dict) -> None:
    if identifier in objects:
        raise SystemExit(f"Duplicate object id for {identifier} ({comment})")
    body = {"isa": isa}
    body.update(fields)
    objects[identifier] = body
    comments[identifier] = comment


FILE_TYPES = {
    ".swift": "sourcecode.swift",
    ".json": "text.json",
    ".plist": "text.plist.xml",
    ".entitlements": "text.plist.entitlements",
    ".xcassets": "folder.assetcatalog",
    ".xcprivacy": "text.xml",
}


def file_type(relpath: str) -> str:
    suffix = Path(relpath).suffix
    return FILE_TYPES.get(suffix, "text")


def add_file_refs() -> None:
    for relpath in ALL_REAL_FILES:
        name = Path(relpath).name
        add_object(
            file_ref_id(relpath),
            "PBXFileReference",
            name,
            {
                "lastKnownFileType": file_type(relpath),
                "path": name,
                "sourceTree": "<group>",
            },
        )

    add_object(
        APP_PRODUCT_REF,
        "PBXFileReference",
        APP_PRODUCT,
        {
            "explicitFileType": "wrapper.application",
            "includeInIndex": "0",
            "path": APP_PRODUCT,
            "sourceTree": "BUILT_PRODUCTS_DIR",
        },
    )
    add_object(
        KEYBOARD_PRODUCT_REF,
        "PBXFileReference",
        KEYBOARD_PRODUCT,
        {
            "explicitFileType": "wrapper.app-extension",
            "includeInIndex": "0",
            "path": KEYBOARD_PRODUCT,
            "sourceTree": "BUILT_PRODUCTS_DIR",
        },
    )
    add_object(
        TESTS_PRODUCT_REF,
        "PBXFileReference",
        TESTS_PRODUCT,
        {
            "explicitFileType": "wrapper.cfbundle",
            "includeInIndex": "0",
            "path": TESTS_PRODUCT,
            "sourceTree": "BUILT_PRODUCTS_DIR",
        },
    )


def add_groups() -> None:
    tree: dict = {}
    for relpath in ALL_REAL_FILES:
        parts = relpath.split("/")
        node = tree
        for part in parts[:-1]:
            node = node.setdefault(part, {})
        node[f"__file__{parts[-1]}"] = relpath

    def emit_group(relpath: str, group_path: str, node: dict) -> str:
        # `relpath` is the full project-relative directory used for the stable
        # object id; `group_path` is only this group's path segment relative to
        # its parent group, so nested groups never repeat parent path segments.
        identifier = group_id(relpath)
        child_refs: list[dict] = []
        dirs = sorted(k for k in node if not k.startswith("__file__"))
        files = sorted(k[len("__file__"):] for k in node if k.startswith("__file__"))
        for directory in dirs:
            child_path = f"{relpath}/{directory}" if relpath else directory
            child_refs.append(ref(emit_group(child_path, directory, node[directory]), directory))
        for filename in files:
            rel = node[f"__file__{filename}"]
            child_refs.append(ref(file_ref_id(rel), filename))
        add_object(
            identifier,
            "PBXGroup",
            group_path or "Main",
            {
                "children": child_refs,
                "path": group_path,
                "sourceTree": "<group>",
            },
        )
        return identifier

    # Main group is virtual (no path); its children carry their own paths.
    main_children: list[dict] = []
    for top in sorted(k for k in tree if not k.startswith("__file__")):
        main_children.append(ref(emit_group(top, top, tree[top]), top))
    for filename in sorted(k[len("__file__"):] for k in tree if k.startswith("__file__")):
        rel = tree[f"__file__{filename}"]
        main_children.append(ref(file_ref_id(rel), filename))

    add_object(
        PRODUCTS_GROUP_ID,
        "PBXGroup",
        "Products",
        {
            "children": [
                ref(APP_PRODUCT_REF, APP_PRODUCT),
                ref(KEYBOARD_PRODUCT_REF, KEYBOARD_PRODUCT),
                ref(TESTS_PRODUCT_REF, TESTS_PRODUCT),
            ],
            "name": "Products",
            "sourceTree": "<group>",
        },
    )
    main_children.append(ref(PRODUCTS_GROUP_ID, "Products"))

    add_object(
        MAIN_GROUP_ID,
        "PBXGroup",
        "Main",
        {
            "children": main_children,
            "sourceTree": "<group>",
        },
    )


def add_build_files() -> dict[tuple[str, str], list[str]]:
    buckets: dict[tuple[str, str], list[str]] = {}

    def add(target: str, phase: str, files: list[str]) -> None:
        for relpath in files:
            identifier = build_file_id(target, phase, relpath)
            name = Path(relpath).name
            add_object(
                identifier,
                "PBXBuildFile",
                f"{name} in {phase.capitalize()}",
                {"fileRef": ref(file_ref_id(relpath), name)},
            )
            buckets.setdefault((target, phase), []).append(identifier)

    add("app", "sources", APP_SOURCES)
    add("app", "resources", APP_RESOURCES)
    add("keyboard", "sources", KEYBOARD_SOURCES)
    add("keyboard", "resources", KEYBOARD_RESOURCES)
    add("tests", "sources", TEST_SOURCES)
    add("tests", "resources", TEST_RESOURCES)

    embed_id = build_file_id("app", "embed", KEYBOARD_PRODUCT)
    add_object(
        embed_id,
        "PBXBuildFile",
        f"{KEYBOARD_PRODUCT} in Embed App Extensions",
        {
            "fileRef": ref(KEYBOARD_PRODUCT_REF, KEYBOARD_PRODUCT),
            "settings": {"ATTRIBUTES": ["RemoveHeadersOnCopy"]},
        },
    )
    buckets.setdefault(("app", "embed"), []).append(embed_id)
    return buckets


def add_phases(buckets: dict[tuple[str, str], list[str]]) -> None:
    def build_file_refs(ids: list[str]) -> list[dict]:
        return [ref(identifier, comments[identifier]) for identifier in ids]

    for identifier, comment, key in (
        (APP_SOURCES_PHASE, "Sources", ("app", "sources")),
        (KEYBOARD_SOURCES_PHASE, "Sources", ("keyboard", "sources")),
        (TESTS_SOURCES_PHASE, "Sources", ("tests", "sources")),
    ):
        add_object(
            identifier,
            "PBXSourcesBuildPhase",
            comment,
            {
                "buildActionMask": "2147483647",
                "files": build_file_refs(buckets.get(key, [])),
                "runOnlyForDeploymentPostprocessing": "0",
            },
        )

    for identifier, comment in (
        (APP_FRAMEWORKS_PHASE, "Frameworks"),
        (KEYBOARD_FRAMEWORKS_PHASE, "Frameworks"),
        (TESTS_FRAMEWORKS_PHASE, "Frameworks"),
    ):
        add_object(
            identifier,
            "PBXFrameworksBuildPhase",
            comment,
            {
                "buildActionMask": "2147483647",
                "files": [],
                "runOnlyForDeploymentPostprocessing": "0",
            },
        )

    for identifier, comment, key in (
        (APP_RESOURCES_PHASE, "Resources", ("app", "resources")),
        (KEYBOARD_RESOURCES_PHASE, "Resources", ("keyboard", "resources")),
        (TESTS_RESOURCES_PHASE, "Resources", ("tests", "resources")),
    ):
        add_object(
            identifier,
            "PBXResourcesBuildPhase",
            comment,
            {
                "buildActionMask": "2147483647",
                "files": build_file_refs(buckets.get(key, [])),
                "runOnlyForDeploymentPostprocessing": "0",
            },
        )

    add_object(
        APP_EMBED_PHASE,
        "PBXCopyFilesBuildPhase",
        "Embed App Extensions",
        {
            "buildActionMask": "2147483647",
            "dstPath": "",
            "dstSubfolderSpec": "13",
            "files": build_file_refs(buckets.get(("app", "embed"), [])),
            "name": "Embed App Extensions",
            "runOnlyForDeploymentPostprocessing": "0",
        },
    )


def add_dependencies_and_targets() -> None:
    add_object(
        KEYBOARD_PROXY_ID,
        "PBXContainerItemProxy",
        "PBXContainerItemProxy",
        {
            "containerPortal": ref(PROJECT_ID, "Project object"),
            "proxyType": "1",
            "remoteGlobalIDString": KEYBOARD_TARGET_ID,
            "remoteInfo": "LingoKeyKeyboard",
        },
    )
    add_object(
        KEYBOARD_DEPENDENCY_ID,
        "PBXTargetDependency",
        "PBXTargetDependency",
        {
            "target": ref(KEYBOARD_TARGET_ID, "LingoKeyKeyboard"),
            "targetProxy": ref(KEYBOARD_PROXY_ID, "PBXContainerItemProxy"),
        },
    )
    add_object(
        TESTS_PROXY_ID,
        "PBXContainerItemProxy",
        "PBXContainerItemProxy",
        {
            "containerPortal": ref(PROJECT_ID, "Project object"),
            "proxyType": "1",
            "remoteGlobalIDString": APP_TARGET_ID,
            "remoteInfo": "LingoKey",
        },
    )
    add_object(
        TESTS_DEPENDENCY_ID,
        "PBXTargetDependency",
        "PBXTargetDependency",
        {
            "target": ref(APP_TARGET_ID, "LingoKey"),
            "targetProxy": ref(TESTS_PROXY_ID, "PBXContainerItemProxy"),
        },
    )

    add_object(
        APP_TARGET_ID,
        "PBXNativeTarget",
        "LingoKey",
        {
            "buildConfigurationList": ref(config_list_id("app"), "Build configuration list for PBXNativeTarget \"LingoKey\""),
            "buildPhases": [
                ref(APP_SOURCES_PHASE, "Sources"),
                ref(APP_FRAMEWORKS_PHASE, "Frameworks"),
                ref(APP_RESOURCES_PHASE, "Resources"),
                ref(APP_EMBED_PHASE, "Embed App Extensions"),
            ],
            "buildRules": [],
            "dependencies": [ref(KEYBOARD_DEPENDENCY_ID, "PBXTargetDependency")],
            "name": "LingoKey",
            "productName": "LingoKey",
            "productReference": ref(APP_PRODUCT_REF, APP_PRODUCT),
            "productType": "com.apple.product-type.application",
        },
    )
    add_object(
        KEYBOARD_TARGET_ID,
        "PBXNativeTarget",
        "LingoKeyKeyboard",
        {
            "buildConfigurationList": ref(config_list_id("keyboard"), "Build configuration list for PBXNativeTarget \"LingoKeyKeyboard\""),
            "buildPhases": [
                ref(KEYBOARD_SOURCES_PHASE, "Sources"),
                ref(KEYBOARD_FRAMEWORKS_PHASE, "Frameworks"),
                ref(KEYBOARD_RESOURCES_PHASE, "Resources"),
            ],
            "buildRules": [],
            "dependencies": [],
            "name": "LingoKeyKeyboard",
            "productName": "LingoKeyKeyboard",
            "productReference": ref(KEYBOARD_PRODUCT_REF, KEYBOARD_PRODUCT),
            "productType": "com.apple.product-type.app-extension",
        },
    )
    add_object(
        TESTS_TARGET_ID,
        "PBXNativeTarget",
        "LingoKeyTests",
        {
            "buildConfigurationList": ref(config_list_id("tests"), "Build configuration list for PBXNativeTarget \"LingoKeyTests\""),
            "buildPhases": [
                ref(TESTS_SOURCES_PHASE, "Sources"),
                ref(TESTS_FRAMEWORKS_PHASE, "Frameworks"),
                ref(TESTS_RESOURCES_PHASE, "Resources"),
            ],
            "buildRules": [],
            "dependencies": [ref(TESTS_DEPENDENCY_ID, "PBXTargetDependency")],
            "name": "LingoKeyTests",
            "productName": "LingoKeyTests",
            "productReference": ref(TESTS_PRODUCT_REF, TESTS_PRODUCT),
            "productType": "com.apple.product-type.bundle.unit-test",
        },
    )


def add_configurations() -> None:
    def configuration(identifier: str, name: str, settings: dict) -> None:
        add_object(
            identifier,
            "XCBuildConfiguration",
            name,
            {"buildSettings": settings, "name": name},
        )

    for name in ("Debug", "Release"):
        is_debug = name == "Debug"
        configuration(config_id("project", name), name, project_settings(is_debug))
        configuration(config_id("app", name), name, app_settings(is_debug))
        configuration(config_id("keyboard", name), name, keyboard_settings(is_debug))
        configuration(config_id("tests", name), name, tests_settings(is_debug))

    def configuration_list(identifier: str, owner: str) -> None:
        add_object(
            identifier,
            "XCConfigurationList",
            "Build configuration list",
            {
                "buildConfigurations": [
                    ref(config_id(owner, "Debug"), "Debug"),
                    ref(config_id(owner, "Release"), "Release"),
                ],
                "defaultConfigurationIsVisible": "0",
                "defaultConfigurationName": "Release",
            },
        )

    configuration_list(config_list_id("project"), "project")
    configuration_list(config_list_id("app"), "app")
    configuration_list(config_list_id("keyboard"), "keyboard")
    configuration_list(config_list_id("tests"), "tests")


def add_project() -> None:
    add_object(
        PROJECT_ID,
        "PBXProject",
        "Project object",
        {
            "attributes": {
                "BuildIndependentTargetsInParallel": "1",
                "LastSwiftUpdateCheck": "1600",
                "LastUpgradeCheck": "1600",
                "TargetAttributes": {
                    APP_TARGET_ID: {
                        "CreatedOnToolsVersion": "16.0",
                        "ProvisioningStyle": "Automatic",
                    },
                    KEYBOARD_TARGET_ID: {
                        "CreatedOnToolsVersion": "16.0",
                        "ProvisioningStyle": "Automatic",
                    },
                    TESTS_TARGET_ID: {
                        "CreatedOnToolsVersion": "16.0",
                        "ProvisioningStyle": "Automatic",
                        "TestTargetID": APP_TARGET_ID,
                    },
                },
            },
            "buildConfigurationList": ref(config_list_id("project"), "Build configuration list for PBXProject \"LingoKey\""),
            "compatibilityVersion": "Xcode 14.0",
            "developmentRegion": "en",
            "hasScannedForEncodings": "0",
            "knownRegions": ["en", "Base"],
            "mainGroup": ref(MAIN_GROUP_ID, "Main"),
            "productRefGroup": ref(PRODUCTS_GROUP_ID, "Products"),
            "projectDirPath": "",
            "projectRoot": "",
            "targets": [
                ref(APP_TARGET_ID, "LingoKey"),
                ref(KEYBOARD_TARGET_ID, "LingoKeyKeyboard"),
                ref(TESTS_TARGET_ID, "LingoKeyTests"),
            ],
        },
    )


def build_pbxproj() -> str:
    add_file_refs()
    add_groups()
    buckets = add_build_files()
    add_phases(buckets)
    add_dependencies_and_targets()
    add_configurations()
    add_project()

    section_order = [
        "PBXBuildFile",
        "PBXContainerItemProxy",
        "PBXCopyFilesBuildPhase",
        "PBXFileReference",
        "PBXFrameworksBuildPhase",
        "PBXGroup",
        "PBXNativeTarget",
        "PBXProject",
        "PBXResourcesBuildPhase",
        "PBXSourcesBuildPhase",
        "PBXTargetDependency",
        "XCBuildConfiguration",
        "XCConfigurationList",
    ]

    lines = [
        "// !$*UTF8*$!",
        "{",
        "\tarchiveVersion = 1;",
        "\tclasses = {",
        "\t};",
        "\tobjectVersion = 56;",
        "\tobjects = {",
        "",
    ]
    for section in section_order:
        ids = sorted(i for i, obj in objects.items() if obj["isa"] == section)
        if not ids:
            continue
        lines.append(f"/* Begin {section} section */")
        for identifier in ids:
            body = serialize_pbx(objects[identifier], 2)
            lines.append(f"\t\t{identifier} /* {comments[identifier]} */ = {body};")
        lines.append(f"/* End {section} section */")
        lines.append("")
    lines.append("\t};")
    lines.append(f"\trootObject = {PROJECT_ID} /* Project object */;")
    lines.append("}")
    lines.append("")
    return "\n".join(lines)


def build_scheme() -> str:
    def buildable(
        identifier: str, buildable_name: str, blueprint_name: str, indent: str
    ) -> str:
        return (
            f'{indent}<BuildableReference\n'
            f'{indent}   BuildableIdentifier = "primary"\n'
            f'{indent}   BlueprintIdentifier = "{identifier}"\n'
            f'{indent}   BuildableName = "{buildable_name}"\n'
            f'{indent}   BlueprintName = "{blueprint_name}"\n'
            f'{indent}   ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">\n'
            f'{indent}</BuildableReference>'
        )

    app_ref_9 = buildable(APP_TARGET_ID, APP_PRODUCT, "LingoKey", " " * 9)
    app_ref_12 = buildable(APP_TARGET_ID, APP_PRODUCT, "LingoKey", " " * 12)
    keyboard_ref_12 = buildable(KEYBOARD_TARGET_ID, KEYBOARD_PRODUCT, "LingoKeyKeyboard", " " * 12)
    tests_ref_12 = buildable(TESTS_TARGET_ID, TESTS_PRODUCT, "LingoKeyTests", " " * 12)

    return f"""<?xml version="1.0" encoding="UTF-8"?>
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
{app_ref_12}
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
{keyboard_ref_12}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "YES">
{tests_ref_12}
         </TestableReference>
      </Testables>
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
{app_ref_9}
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
{app_ref_9}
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


def main() -> None:
    pbxproj = build_pbxproj()
    scheme = build_scheme()
    PROJECT_DIR.mkdir(parents=True, exist_ok=True)
    SCHEME_PATH.parent.mkdir(parents=True, exist_ok=True)
    PBXPROJ_PATH.write_text(pbxproj, encoding="utf-8", newline="\n")
    SCHEME_PATH.write_text(scheme, encoding="utf-8", newline="\n")
    print(f"Wrote {PBXPROJ_PATH.relative_to(ROOT)} ({len(pbxproj.encode('utf-8'))} bytes)")
    print(f"Wrote {SCHEME_PATH.relative_to(ROOT)} ({len(scheme.encode('utf-8'))} bytes)")
    print(
        "Targets: LingoKey "
        f"({len(APP_SOURCES)} sources, {len(APP_RESOURCES)} resources), "
        f"LingoKeyKeyboard ({len(KEYBOARD_SOURCES)} sources, {len(KEYBOARD_RESOURCES)} resources), "
        f"LingoKeyTests ({len(TEST_SOURCES)} sources)"
    )


if __name__ == "__main__":
    main()
