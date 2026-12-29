#!/usr/bin/env python3
"""Refresh the signed Moonfin macOS release."""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

from notification_process import run as run_command
from update_transaction import commit_files, preview

PACKAGE = Path(__file__).resolve().parent
REPO = "Moonfin-Client/Moonfin-Core"


def command(*args: str) -> str:
    result = run_command(
        args, check=False, capture_output=True, text=True, timeout=1800
    )
    if result.returncode:
        raise RuntimeError(f"{' '.join(args[:2])}: {result.stderr.strip()}")
    return result.stdout.strip()


def github_json(path: str) -> dict:
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "nix-conf-updater",
    }
    if token := os.environ.get("GITHUB_TOKEN"):
        headers["Authorization"] = f"Bearer {token}"
    request = urllib.request.Request(
        f"https://api.github.com/repos/{REPO}/{path}", headers=headers
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        value = json.load(response)
    if not isinstance(value, dict):
        raise TypeError("unexpected GitHub API response")
    return value


def release(version: str | None) -> tuple[str, dict]:
    path = (
        "releases/latest"
        if version is None
        else f"releases/tags/{urllib.parse.quote(version, safe='')}"
    )
    data = github_json(path)
    tag = data["tag_name"]
    if (
        data.get("draft")
        or data.get("prerelease")
        or not re.fullmatch(r"\d+\.\d+\.\d+", tag)
    ):
        raise ValueError(f"unsupported release: {tag}")
    return tag, data


def prefetch(url: str) -> str:
    result = json.loads(command("nix", "store", "prefetch-file", "--json", url))
    if not result.get("hash", "").startswith("sha256-"):
        raise ValueError(f"missing source hash for {url}")
    return result["hash"]


def field(source: str, name: str) -> str:
    values = re.findall(rf'^  {re.escape(name)} = "([^"]+)";$', source, re.MULTILINE)
    if len(values) != 1:
        raise ValueError(f"expected one {name} field in source.nix")
    return values[0]


def replace(source: str, name: str, value: str) -> str:
    if not re.fullmatch(r"[A-Za-z0-9+./=:_-]+", value):
        raise ValueError(f"invalid {name}: {value!r}")
    old = field(source, name)
    return source.replace(f'  {name} = "{old}";', f'  {name} = "{value}";', 1)


def asset_hash(data: dict, tag: str) -> tuple[str, str]:
    name = f"Moonfin_macOS_v{tag}.dmg"
    assets = [asset for asset in data["assets"] if asset["name"] == name]
    if len(assets) != 1:
        raise ValueError(f"expected one macOS asset named {name}")
    asset = assets[0]
    expected = f"https://github.com/{REPO}/releases/download/{tag}/{name}"
    if asset.get("browser_download_url") != expected:
        raise ValueError("macOS asset must use the exact selected GitHub release URL")
    digest = asset.get("digest", "")
    if re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        digest_hash = "sha256-" + base64.b64encode(bytes.fromhex(digest[7:])).decode()
    else:
        digest_hash = prefetch(asset["browser_download_url"])
    return asset["browser_download_url"], digest_hash


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", help="select a stable release tag")
    parser.add_argument(
        "--dry-run", action="store_true", help="preview without editing"
    )
    args = parser.parse_args(argv)
    source_path = PACKAGE / "source.nix"
    source = source_path.read_text()
    tag, data = release(args.version)
    current = field(source, "version")
    if tag == current:
        print(f"Moonfin {tag} is current")
        return 0

    url, dmg_hash = asset_hash(data, tag)
    updated = source
    for name, value in (("version", tag), ("url", url), ("hash", dmg_hash)):
        updated = replace(updated, name, value)
    print(f"Moonfin {current} -> {tag}\nmacOS asset: {dmg_hash}")
    changes = {source_path: updated}
    preview(changes)
    if args.dry_run:
        return 0
    commit_files(changes)
    print("Updated the release pin; build on macOS before adoption")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (
        OSError,
        RuntimeError,
        TypeError,
        ValueError,
        subprocess.CalledProcessError,
    ) as error:
        print(f"update failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error
