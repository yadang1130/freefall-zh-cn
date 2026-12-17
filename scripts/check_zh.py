"""Validate the two Freefall language packs and flag common unlocalized UI calls."""

from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path

APP = Path(__file__).resolve().parents[1] / "app"
QUOTED = r'"(?:[^"\\]|\\.)*"'
ROW = re.compile(rf"({QUOTED})\s*=\s*({QUOTED})\s*;")
SLOT = re.compile(r"\{\d+\}|%\.\d+f|%")
LOOKUP = re.compile(rf"\bffText\(\s*({QUOTED})")
# SwiftUI/AppKit calls are a heuristic. Ignore fixtures, symbol names, brands
# and literal hotkeys. Dynamic text and model responses need human review.
LABEL = re.compile(
    r"\b(?:(?:Text|Button|BlockMenuItem|Label|Picker|Toggle|TextField|Section|GroupBox|SecureField|"
    r"LabeledContent|Menu|FormHeader|alert|help|accessibilityLabel|accessibilityHint|"
    r"setAccessibilityLabel|obLabel|obControl)\(\s*(?:verbatim:\s*)?"
    r"|(?:NSMenuItem|NSMenu)\(\s*title:\s*|addItem\(\s*withTitle:\s*"
    r"|(?:messageText|informativeText|toolTip|placeholderString)\s*=\s*)"
    rf"({QUOTED})"
)


def read_table(path: Path) -> dict[str, str]:
    table = {}
    for number, row in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not row.strip() or row.lstrip().startswith("//"):
            continue
        match = ROW.fullmatch(row.strip())
        if not match:
            raise ValueError(f"{path}:{number} 需要单行的双引号键值对")
        key, value = map(json.loads, match.groups())
        if not key or key in table or not value.strip():
            raise ValueError(f"{path}:{number} 键重复或内容为空 {key!r}")
        table[key] = value
    if not table:
        raise ValueError(f"{path} 没有条目")
    return table


def check(app: Path) -> int:
    errors = []
    missing = []
    count = 0
    for name in ("InfoPlist", "Interface"):
        en, zh = (
            read_table(app / "Localization" / f"{lang}.lproj" / f"{name}.strings")
            for lang in ("en", "zh-Hans")
        )
        count += len(zh)
        for key in sorted(en.keys() ^ zh.keys()):
            language = "中文" if key in en else "英文"
            errors.append(f"{name} 缺少{language}条目 {key!r}")
        for key in sorted(en.keys() & zh.keys()):
            if name == "Interface" and en[key] != key:
                errors.append(f"英文原文和键不一致 {key!r}")
            if Counter(SLOT.findall(en[key])) != Counter(SLOT.findall(zh[key])):
                errors.append(f"占位符不一致 {key!r}")
            if "%." in en[key] and re.findall(r"%[^ ]*", en[key]) != re.findall(r"%[^ ]*", zh[key]):
                errors.append(f"格式说明符不一致 {key!r}")
            if zh[key] == en[key]:
                missing.append(f"{name} 中文和英文相同 {key!r}")
        if name == "Interface":
            keys = zh.keys()

    for target in ("FreefallCore", "FreefallApp", "FreefallClient"):
        for path in sorted((app / "Sources" / target).rglob("*.swift")):
            if path.name.endswith("Shots.swift") or path.name in {"SelfTest.swift", "DemoStage.swift"}:
                continue
            source = path.read_text(encoding="utf-8")
            for pattern in (LOOKUP, LABEL):
                for match in pattern.finditer(source):
                    prefix = source[:match.start()]
                    if prefix.rsplit("\n", 1)[-1].lstrip().startswith("//"):
                        continue
                    location = f"{path.relative_to(app)}:{prefix.count(chr(10)) + 1}"
                    raw = match[1]
                    if pattern is LABEL:
                        literal = re.sub(r"\\\((?:[^()]|\([^()]*\))*\)", "", raw)
                        if literal not in {'"Freefall"', '"English"'} and re.search("[a-zA-Z]{2}", literal):
                            missing.append(f"{location} 疑似未接入语言包 {raw}")
                    elif json.loads(raw) not in keys:
                        missing.append(f"{location} 缺少译文 {raw}")
    for line in errors:
        print(f"错误  {line}", file=sys.stderr)
    for line in missing:
        print(f"提示  {line}", file=sys.stderr)
    print(f"语言包检查完成，共 {count} 项，{len(errors)} 个错误，{len(missing)} 条待翻译提示。")
    return int(bool(errors))


if __name__ == "__main__":
    try:
        sys.exit(check(APP))
    except (ValueError, OSError) as exc:
        sys.exit(f"语言包读取失败。{exc}")
