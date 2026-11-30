#!/usr/bin/env python3
"""Remove the Zwift window rule from a Hyprland config. Leaves every other rule."""

import pathlib
import sys


def remove_zwift_rule(text: str) -> str:
    lines = text.splitlines(keepends=True)
    out = []
    index = 0
    while index < len(lines):
        line = lines[index]
        if line.startswith("-- BEGIN omarchy-zwift"):
            while index < len(lines) and not lines[index].startswith("-- END omarchy-zwift"):
                index += 1
            index += 1
            continue
        if "o.window" in line and "zwiftapp" in line:
            while out and out[-1].strip() == "":
                out.pop()
            comments = []
            while out and out[-1].lstrip().startswith("--"):
                comments.append(out.pop())
            comments.reverse()
            if not any("Zwift" in item or "zwift" in item for item in comments):
                out.extend(comments)
            depth = 0
            while index < len(lines):
                depth += lines[index].count("{") - lines[index].count("}")
                index += 1
                if depth <= 0:
                    break
            continue
        out.append(line)
        index += 1
    result = "".join(out)
    while "\n\n\n" in result:
        result = result.replace("\n\n\n", "\n\n")
    if result and not result.endswith("\n"):
        result += "\n"
    return result


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: remove-zwift-rule.py hyprland.lua")
    path = pathlib.Path(sys.argv[1])
    path.write_text(remove_zwift_rule(path.read_text()))


if __name__ == "__main__":
    main()
