"""Raise the application's upstream minimum to the given one and print it."""

import pathlib
import plistlib
import re
import sys

path = pathlib.Path(sys.argv[1])
info = plistlib.loads(path.read_bytes())
minimum = info.get("LSMinimumSystemVersion")
if (
    not isinstance(minimum, str)
    or re.fullmatch(r"[0-9]+(?:\.[0-9]+){0,2}", minimum) is None
):
    raise ValueError(
        "The upstream plist must declare a numeric macOS deployment minimum"
    )


def release(version: str) -> list[int]:
    """Pad a version so that 14 and 14.0 compare as the same release.

    Returns:
        The numbers of the major, minor and patch releases.

    """
    parts = [int(part) for part in version.split(".")]
    return parts + [0] * (3 - len(parts))


default = sys.argv[2]
if release(default) > release(minimum):
    minimum = default
    info["LSMinimumSystemVersion"] = minimum
    path.write_bytes(plistlib.dumps(info))
sys.stdout.write(minimum + "\n")
