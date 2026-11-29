#!/usr/bin/env python3

import subprocess

from pathlib import PurePosixPath


result = subprocess.check_output([
    "git",
    "diff",
    "--cached",
    "--name-only",
    "--diff-filter=ACMR",
    "-z"
])

files = [
    path.decode()
    for path in result.split(b"\0")
    if path
]

blocked = []

for filename in files:

    path = PurePosixPath(filename)

    name = path.name

    forbidden = (
        any(
            part in (
                ".terraform",
                ".venv",
                ".aws",
                "artifacts",
                "backups",
                "__pycache__"
            )
            for part in path.parts
        )
        or (
            name.startswith(".env")
            and name != ".env.example"
        )
        or ".tfstate" in name
        or name.endswith(".tfvars")
        or name.endswith((
            ".tfplan",
            ".dump",
            ".backup",
            ".pem",
            ".key",
            ".pyc"
        ))
        or (
            filename.startswith("onprem/files/")
            and name != ".gitkeep"
        )
    )

    if forbidden:
        blocked.append(filename)

if blocked:

    print("Blocked files:")

    for filename in blocked:
        print(filename)

    raise SystemExit(1)

print(f"Staged files checked: {len(files)}")
print("STAGED_FILE_CHECK_PASSED")
