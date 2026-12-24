"""Resolve a release by version from an isolated local repo, then run a client."""
from pathlib import Path
import json
import os
import subprocess
import tempfile
import zipfile

from source_archive import ROOT


def main():
    version = (ROOT / "VERSION").read_text().strip()
    archive = ROOT / "Build" / f"OneclickAI-{version}-source.zip"
    with tempfile.TemporaryDirectory(prefix="oneclick-client-") as temp:
        workspace = Path(temp).resolve()
        with zipfile.ZipFile(archive) as source:
            source.extractall(workspace)
        library = workspace / "OneclickAI"
        # Keep the generated repository, dummy identity and tag in the temp dir.
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
        for args in (["init", "--quiet"], ["add", "."],
                     ["-c", "user.name=OneclickAI test", "-c", "user.email=test@example.invalid",
                      "commit", "--quiet", "-m", "Package fixture"],
                     ["tag", "v" + version]):
            subprocess.run(["git", *args], cwd=library, check=True, env=env)
        client = workspace / "Consumer"
        sources = client / "Sources" / "OfflineDemo"
        sources.mkdir(parents=True)
        (sources / "main.swift").write_bytes((library / "Examples" / "OfflineDemo.swift").read_bytes())
        (client / "Package.swift").write_text(f"""// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "Consumer",
    platforms: [.macOS(.v13)],
    dependencies: [.package(url: {json.dumps(library.as_uri())}, exact: "{version}")],
    targets: [.executableTarget(name: "OfflineDemo", dependencies: [
        .product(name: "OneclickCore", package: "OneclickAI"),
        .product(name: "OneclickReview", package: "OneclickAI")
    ])]
)
""")
        subprocess.run(["swift", "run", "OfflineDemo"], cwd=client, env=env, check=True, timeout=300)
        print(f"Verified a standalone SwiftPM client against the v{version} source archive.")


if __name__ == "__main__":
    main()
