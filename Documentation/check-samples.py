#!/usr/bin/env python3
"""Compiles every Swift sample of the documentation. Run it with `make test-docs`.

Reads the ```swift blocks of the README, the site pages, the DocC catalogs and the doc comments.
Each block is compiled for the iOS Simulator as the top-level code of a script. The blocks of a site page
form one script, so a block can use what the page showed before it. Everywhere else, each block is a
script of its own. Samples can use the declarations of `SampleSupport.swift`, such as `user` or
`MyViewController`. A script without any import gets the usual ones.

A block with the title "Package.swift" is compiled as arguments of `Package(name:)`. A comment on the line
before a block changes how it is checked:

    <!-- separate example -->              start a new script on a site page
    <!-- sample: macOS -->                 compile it for macOS
    <!-- sample: manifest -->              compile it as arguments of `Package(name:)`
    <!-- sample: not compiled, <reason> --> skip it, because it is incomplete or shows removed API

On Linux, where CI runs this, only scripts that import no Apple framework are compiled. The others are
parsed, which finds syntax errors only. Run it on a Mac to compile them.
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
SITE = ROOT / "Documentation" / "Site"
BUILD = ROOT / ".build" / "samples"
SUPPORT = ROOT / "Documentation" / "SampleSupport.swift"
MARKER = re.compile(r"<!--\s*sample:\s*(.*?)\s*-->")
SEPARATE = "<!-- separate example -->"
FENCE = re.compile(r'\s*```\s*(\w*)(?:\s+title="([^"]*)")?')
# Swift fences that the check would miss: inside a quote or a list, or with other characters.
MISSED_FENCE = re.compile(r"\s*(?:(?:(?:[>*+-]|\d+\.)\s*)+(?:`{3,}|~{3,})|`{4,}|~{3,})\s*swift", re.IGNORECASE)
IMPORT = re.compile(r"^\s*(?:@testable )?import (\w+)", re.MULTILINE)
IS_LINUX = sys.platform == "linux"
SCHEME = "swift-snapshot-testing-Package"
MODULES = [
    "InlineSnapshotTesting", "ModernCustomDump", "SnapshotPreviews", "SnapshotTesting",
    "SnapshotTestingCustomDump", "SwiftUI", "Testing", "WebKit", "XCTest",
]
# The targets whose samples can use views without importing a framework.
UI_TARGETS = {"SnapshotPreviews", "SnapshotTesting"}
APPLE_FRAMEWORKS = {"AppKit", "SwiftUI", "UIKit", "UserNotifications", "WebKit"}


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
    is_separate: bool

    @property
    def location(self):
        return f"{self.path.relative_to(ROOT)}:{self.line}"


@dataclass
class Script:
    kind: str
    samples: list[Sample]

    @property
    def location(self):
        return self.samples[0].location

    @property
    def imports(self):
        return {name for sample in self.samples for name in IMPORT.findall(sample.code)}

    @property
    def is_compiled(self):
        """Whether this system can compile the script."""
        if not IS_LINUX or self.kind == "manifest":
            return True
        if not self.imports:
            return self.samples[0].path.relative_to(ROOT).parts[1] not in UI_TARGETS
        return not self.imports & APPLE_FRAMEWORKS


def samples(path):
    """The Swift samples of a Markdown file, or of the doc comments of a Swift file."""
    lines = path.read_text().splitlines()
    if path.suffix == ".swift":
        lines = [re.sub(r"^\s*/// ?", "", line) if re.match(r"\s*///", line) else "" for line in lines]
    kind, block, language, start, is_separate = "iOS", None, "", 0, False
    for number, line in enumerate(lines, 1):
        fence = FENCE.match(line)
        if block is None and MISSED_FENCE.match(line):
            sys.exit(f"{path.relative_to(ROOT)}:{number}: write this sample with a plain ```swift fence")
        if block is not None:
            if fence and fence.group(1):
                break
            if fence:
                if language == "swift":
                    yield Sample(path, start, kind, "\n".join(block) + "\n", is_separate)
                    is_separate = False
                block, kind = None, "iOS"
            else:
                block.append(line)
        elif fence:
            block, language, start = [], fence.group(1).lower(), number + 1
            if fence.group(2) == "Package.swift":
                kind = "manifest"
        elif line.strip() == SEPARATE:
            is_separate = True
        elif marker := MARKER.search(line):
            kind = marker.group(1)
        elif line.strip():
            kind = "iOS"
    if block is not None:
        sys.exit(f"{path.relative_to(ROOT)}:{start - 1}: this block is not closed")


def scripts(samples):
    """Joins the samples of each site page. Those for iOS and macOS form different scripts."""
    latest = {}
    for sample in samples:
        key = (sample.path, sample.kind)
        script = latest.get(key)
        if script and SITE in sample.path.parents and sample.kind != "manifest" and not sample.is_separate:
            script.samples.append(sample)
        else:
            latest[key] = Script(sample.kind, [sample])
            yield latest[key]


def output(*command):
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout.strip()


def toolchain():
    return Path(shutil.which("swiftc") if IS_LINUX else output("xcrun", "--find", "swiftc")).resolve().parent.parent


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
    return with_support(command, BUILD / platform.name)


def linux_compiler():
    """Builds the package on Linux, and returns the command that compiles a file against it."""
    build = ["swift", "build", "--package-path", ROOT]
    if subprocess.run(build).returncode:
        sys.exit("The package does not build.")
    products = Path(output(*build, "--show-bin-path"))
    c_shims = ROOT / ".build/checkouts/swift-syntax/Sources/_SwiftSyntaxCShims/include"
    command = ["swiftc", "-swift-version", "6", "-I", products, "-I", products / "Modules", "-I", c_shims,
               "-I", BUILD / "Linux", "-suppress-warnings"]
    return with_support(command, BUILD / "Linux")


def with_support(command, directory):
    """Compiles `SampleSupport.swift` into a directory, and adds it to the command."""
    directory.mkdir()
    subprocess.run(
        command + ["-emit-module", "-parse-as-library", "-enable-testing", "-module-name", "MyFeature",
                   "-emit-module-path", directory / "MyFeature.swiftmodule", SUPPORT],
        check=True,
    )
    return command + ["-Xfrontend", "-testable-import-module", "-Xfrontend", "MyFeature"]


def manifest_compiler():
    command = ["swiftc"] if IS_LINUX else ["xcrun", "--sdk", "macosx", "swiftc"]
    return command + ["-swift-version", "6", "-package-description-version", "6.4",
                      "-I", toolchain() / "lib/swift/pm/ManifestAPI"]


def unknown_products(manifest_samples):
    """The dependencies in manifest samples that this package does not have. The compiler accepts any name."""
    package = json.loads(output("swift", "package", "--package-path", ROOT, "dump-package"))
    known = {(product["name"], package["name"]) for product in package["products"]}
    for sample in manifest_samples:
        for name in re.findall(r'\.product\(\s*name:\s*"(.*?)",\s*package:\s*"(.*?)"', sample.code):
            if name not in known:
                yield f"{sample.location}: '{name[0]}' of '{name[1]}' is not a product of this package"


def source(script):
    if script.kind == "manifest":
        sample = script.samples[0]
        location = f'#sourceLocation(file: "{sample.path}", line: {sample.line - 1})\n'
        return f'import PackageDescription\n{location}let package = Package(name: "MyApp",\n{sample.code})\n'
    code = "".join(
        f'#sourceLocation(file: "{sample.path}", line: {sample.line})\n{sample.code}' for sample in script.samples
    )
    modules = [] if script.imports else MODULES + [PLATFORMS[script.kind].ui_framework]
    if IS_LINUX:
        # NB: Foundation has URLRequest in a module of its own on Linux.
        modules = ["FoundationNetworking"] + [module for module in modules if module not in APPLE_FRAMEWORKS]
    return "".join(f"import {module}\n" for module in modules) + code


def check(numbered_script, commands):
    number, script = numbered_script
    directory = BUILD / str(number)
    directory.mkdir()
    (directory / "main.swift").write_text(source(script))
    if script.is_compiled:
        # NB: Type checking alone misses errors that later passes find, such as data races.
        command = commands[script.kind] + ["-emit-sil", "-o", "/dev/null", "-module-name", f"Sample{number}"]
    else:
        command = ["swiftc", "-frontend", "-parse", "-swift-version", "6"]
    result = subprocess.run(command + [directory / "main.swift"], capture_output=True, text=True)
    return result.returncode == 0, result.stderr


def jobs():
    return min(6, os.cpu_count() or 1)


def main():
    files = [ROOT / "README.md"]
    files += sorted(SITE.rglob("*.md"))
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
    if IS_LINUX:
        commands = dict.fromkeys(PLATFORMS, linux_compiler())
    else:
        commands = {name: compiler(platform) for name, platform in PLATFORMS.items()}
    commands["manifest"] = manifest_compiler()

    checked = list(scripts(compiled))
    with ThreadPoolExecutor(jobs()) as executor:
        results = list(executor.map(lambda item: check(item, commands), enumerate(checked, 1)))
    failed = [(script, errors) for script, (passed, errors) in zip(checked, results) if not passed]
    for script, errors in failed:
        print(f"{script.location}: this script does not compile\n{errors}")
    parsed = [sample for script in checked if not script.is_compiled for sample in script.samples]
    print(f"Checked {len(compiled)} samples in {len(checked)} scripts. {len(failed)} scripts failed. "
          f"{len(skipped)} samples are marked as not compiled.")
    if parsed:
        print(f"{len(parsed)} of the samples were only parsed, because they need Apple's frameworks.")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
