"""Merge top-level Codex preferences without reformatting local TOML."""

import json
import os
from pathlib import Path
import re
import sys
import tempfile
import tomllib


def merge(text, defaults):
    local = tomllib.loads(text)
    for key, value in defaults.items():
        if not re.fullmatch(r"[a-zA-Z0-9_-]+", key) or type(value) not in (str, bool, int):
            raise ValueError(f"unsupported shared preference: {key}")
        if type(local.get(key)) is type(value) and local[key] == value:
            continue
        encoded = json.dumps(value, ensure_ascii=False)
        if key not in local:
            # TOML root keys must precede the first table.
            text = f"{key} = {encoded}\n" + text
        else:
            # Preserve the key's spacing and any trailing comment. A matching
            # line in a multiline string or a nested table must never be edited.
            if type(local[key]) not in (str, bool, int):
                raise ValueError(f"cannot replace non-scalar setting: {key}")
            assignment = rf'''^([ \t]*(?:{key}|"{key}"|'{key}')[ \t]*=[ \t]*)'''
            scalar = r'''(?:"(?:\\.|[^"\\\n])*"|'[^'\n]*'|[^ \t#\r\n"']+)'''
            pattern = assignment + scalar + r"(?=[ \t]*(?:#|\r?$))"
            text, count = re.subn(
                pattern, lambda m: m[1] + encoded, text, count=1, flags=re.MULTILINE
            )
            if not count:
                raise ValueError(f"cannot safely replace {key}")
    # Reparse and verify the entire document before replacing anything.
    if tomllib.loads(text) != {**local, **defaults}:
        raise ValueError("merge would change unrelated Codex settings")
    return text


def main(src, dest, mode):
    if dest.is_symlink() and os.readlink(dest) != str(src):
        raise ValueError(f"unexpected symlink at {dest}")
    if dest.exists() and not dest.is_file():
        raise ValueError(f"expected a file at {dest}")
    defaults = tomllib.loads(src.read_text(encoding="utf-8"))
    original = dest.read_bytes().decode() if dest.exists() else ""
    merged = merge(original, defaults)
    if dest.is_file() and not dest.is_symlink() and original == merged:
        if dest.stat().st_mode & 0o777 == 0o600:
            return
    if mode == "check":
        sys.exit(3)
    dest.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    tmp = tempfile.NamedTemporaryFile(dir=dest.parent, delete=False)
    try:
        with tmp:
            tmp.write(merged.encode())
        os.replace(tmp.name, dest)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
    except (OSError, ValueError) as error:
        sys.exit(f"cannot merge Codex config: {error}")
