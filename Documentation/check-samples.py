#!/usr/bin/env python3
"""Compiles every Swift sample of the documentation. Run it with `make test-docs`.

Reads the ```swift blocks of the README, the site pages, the DocC catalogs and the doc comments.
Each block is compiled for the iOS Simulator by itself, as the top-level code of a script. Samples can
use the declarations of `SampleSupport.swift`, such as `user` or `MyViewController`. A block without any
import gets the usual ones.

A comment on the line before a block changes how it is checked:

    <!-- sample: macOS -->                 compile it for macOS
    <!-- sample: manifest -->              compile it as arguments of `Package(name:)`
    <!-- sample: not compiled, <reason> --> skip it, because it is incomplete or shows removed API
"""

import json
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / ".build" / "samples"
SUPPORT = ROOT / "Documentation" / "SampleSupport.swift"
MARKER = re.compile(r"<!--\s*sample:\s*(.*?)\s*-->")
FENCE = re.compile(r"\s*```\s*(\w*)")
SCHEME = "swift-snapshot-testing-Package"
MODULES = [
    "InlineSnapshotTesting", "ModernCustomDump", "SnapshotPreviews", "SnapshotTesting",
    "SnapshotTestingCustomDump", "SwiftUI", "Testing", "WebKit", "XCTest",
]


@dataclass
class Platform:
    name: str
    sdk: str
    destination: str
    products: str
    target: str
    ui_framework: str


PLATFORMS = {
    "iOS": Platform(
        "iOS", "iphonesimulator", "generic/platform=iOS Simulator", "Debug-iphonesimulator",
        "arm64-apple-ios17.0-simulator", "UIKit",
    ),
    "macOS": Platform("macOS", "macosx", "platform=macOS", "Debug", "arm64-apple-macosx13.0", "AppKit"),
}


@dataclass
class Sample:
    path: Path
    line: int
    kind: str
    code: str

    @property
    def location(self):
        return f"{self.path.relative_to(ROOT)}:{self.line}"


def samples(path):
    """The Swift samples of a Markdown file, or of the doc comments of a Swift file."""
    lines = path.read_text().splitlines()
    if path.suffix == ".swift":
        lines = [re.sub(r"^\s*/// ?", "", line) if re.match(r"\s*///", line) else "" for line in lines]
    kind, block, language, start = "iOS", None, "", 0
    for number, line in enumerate(lines, 1):
        fence = FENCE.match(line)
        if block is not None:
            if fence and fence.group(1):
                break
            if fence:
                if language == "swift":
                    yield Sample(path, start, kind, "\n".join(block) + "\n")
                block, kind = None, "iOS"
            else:
                block.append(line)
        elif fence:
            block, language, start = [], fence.group(1).lower(), number + 1
        elif marker := MARKER.search(line):
            kind = marker.group(1)
        elif line.strip():
            kind = "iOS"
    if block is not None:
        sys.exit(f"{path.relative_to(ROOT)}:{start - 1}: this block is not closed")


def output(*command):
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout.strip()


def toolchain():
    return Path(output("xcrun", "--find", "swiftc")).parent.parent


def compiler(platform):
    """Builds the package for a platform, and returns the command that compiles a file against it."""
    derived_data = BUILD / "DerivedData"
    log = BUILD / f"{platform.name}.log"
    with log.open("w") as file:
        result = subprocess.run(
            ["xcodebuild", "build", "-scheme", SCHEME, "-destination", platform.destination,
             "-derivedDataPath", derived_data, "-jobs", str(jobs())],
            cwd=ROOT, stdout=file, stderr=subprocess.STDOUT,
        )
    if result.returncode:
        sys.exit(f"The package does not build for {platform.name}. See {log}.")
    developer = output("xcrun", "--sdk", platform.sdk, "--show-sdk-platform-path") + "/Developer"
    products = derived_data / "Build" / "Products" / platform.products
    # NB: InlineSnapshotTesting imports SwiftSyntax, which needs this C module.
    c_shims = derived_data / "SourcePackages/checkouts/swift-syntax/Sources/_SwiftSyntaxCShims/include"
    command = [
        "xcrun", "--sdk", platform.sdk, "swiftc", "-swift-version", "6", "-target", platform.target,
        "-I", products, "-I", c_shims, "-I", BUILD / platform.name, "-I", f"{developer}/usr/lib",
        "-F", f"{developer}/Library/Frameworks", "-plugin-path", toolchain() / "lib/swift/host/plugins/testing",
        "-suppress-warnings",
    ]
    (BUILD / platform.name).mkdir()
    subprocess.run(
        command + ["-emit-module", "-parse-as-library", "-enable-testing", "-module-name", "MyFeature",
                   "-emit-module-path", BUILD / platform.name / "MyFeature.swiftmodule", SUPPORT],
        check=True,
    )
    return command + ["-Xfrontend", "-testable-import-module", "-Xfrontend", "MyFeature"]


def manifest_compiler():
    return ["xcrun", "--sdk", "macosx", "swiftc", "-swift-version", "6", "-package-description-version", "6.4",
            "-I", toolchain() / "lib/swift/pm/ManifestAPI"]


def unknown_products(manifest_samples):
    """The dependencies in manifest samples that this package does not have. The compiler accepts any name."""
    package = json.loads(output("xcrun", "swift", "package", "--package-path", ROOT, "dump-package"))
    known = {(product["name"], package["name"]) for product in package["products"]}
    for sample in manifest_samples:
        for name in re.findall(r'\.product\(\s*name:\s*"(.*?)",\s*package:\s*"(.*?)"', sample.code):
            if name not in known:
                yield f"{sample.location}: '{name[0]}' of '{name[1]}' is not a product of this package"


def source(sample):
    if sample.kind == "manifest":
        location = f'#sourceLocation(file: "{sample.path}", line: {sample.line - 1})\n'
        return f'import PackageDescription\n{location}let package = Package(name: "MyApp",\n{sample.code})\n'
    location = f'#sourceLocation(file: "{sample.path}", line: {sample.line})\n'
    if re.search(r"^\s*(@testable )?import ", sample.code, re.MULTILINE):
        return location + sample.code
    modules = MODULES + [PLATFORMS[sample.kind].ui_framework]
    return "".join(f"import {module}\n" for module in modules) + location + sample.code


def check(numbered_sample, commands):
    number, sample = numbered_sample
    directory = BUILD / str(number)
    directory.mkdir()
    (directory / "main.swift").write_text(source(sample))
    # NB: Type checking alone misses errors that later passes find, such as data races.
    result = subprocess.run(
        commands[sample.kind] + ["-emit-sil", "-o", "/dev/null", "-module-name", f"Sample{number}",
                                 directory / "main.swift"],
        capture_output=True, text=True,
    )
    return result.returncode == 0, result.stderr


def jobs():
    return min(6, os.cpu_count() or 1)


def main():
    files = [ROOT / "README.md"]
    files += sorted((ROOT / "Documentation" / "Site").rglob("*.md"))
    files += sorted(path for path in (ROOT / "Sources").rglob("*") if path.suffix in {".md", ".swift"})
    found = [sample for path in files for sample in samples(path)]
    skipped = [sample for sample in found if re.match(r"not compiled, \S", sample.kind)]
    compiled = [sample for sample in found if sample not in skipped]
    unknown = [sample for sample in compiled if sample.kind not in {*PLATFORMS, "manifest"}]
    if unknown:
        sys.exit("\n".join(f"{sample.location}: unknown marker '{sample.kind}'" for sample in unknown))
    if errors := list(unknown_products(sample for sample in compiled if sample.kind == "manifest")):
        sys.exit("\n".join(errors))

    # NB: Keep the build of the package, so that only the first run is slow.
    BUILD.mkdir(parents=True, exist_ok=True)
    for path in BUILD.iterdir():
        if path.is_dir() and path.name != "DerivedData":
            shutil.rmtree(path)
    commands = {name: compiler(platform) for name, platform in PLATFORMS.items()}
    commands["manifest"] = manifest_compiler()

    with ThreadPoolExecutor(jobs()) as executor:
        results = list(executor.map(lambda item: check(item, commands), enumerate(compiled, 1)))
    failed = [(sample, errors) for sample, (passed, errors) in zip(compiled, results) if not passed]
    for sample, errors in failed:
        print(f"{sample.location}: this sample does not compile\n{errors}")
    print(f"{len(compiled) - len(failed)} samples compile, {len(failed)} do not, {len(skipped)} are marked as not compiled.")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
