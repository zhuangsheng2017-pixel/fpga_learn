#!/usr/bin/env python3
"""仓库自检：不需要 Vivado 就能跑的三类检查。

1. 链接      —— 所有 markdown 里的相对链接都能解析到真实文件
2. 布局      —— hw/rtl 恰好 15 个 .v；每课都有 README.md；课号连续
3. 洁净      —— git 跟踪的文件里没有构建产物（.log/.jou/.wdb/.bit/prj/.Xil）

本地： python scripts/ci/check_repo.py
CI ：  同一条命令（.github/workflows/ci.yml）
"""
from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LINK_RE = re.compile(r"\]\(([^)\s]+)\)")
errors: list[str] = []


def check_links() -> int:
    count = 0
    for md in ROOT.rglob("*.md"):
        if ".git" in md.parts:
            continue
        text = md.read_text(encoding="utf-8", errors="replace")
        for m in LINK_RE.finditer(text):
            link = m.group(1)
            if link.startswith(("http://", "https://", "mailto:", "#")):
                continue
            target = link.split("#", 1)[0]
            if not target:
                continue
            if not (md.parent / target).exists():
                errors.append(f"{md.relative_to(ROOT)} -> {link}")
            count += 1
    return count


def check_layout() -> int:
    rtl = sorted((ROOT / "hw" / "rtl").rglob("*.v"))
    if len(rtl) != 15:
        errors.append(f"hw/rtl 下的 .v 应该是 15 个，实际 {len(rtl)} 个")

    lessons = sorted(p for p in (ROOT / "lessons").iterdir() if p.is_dir() and re.match(r"\d\d_", p.name))
    nums = [int(p.name[:2]) for p in lessons]
    if nums != list(range(1, len(nums) + 1)):
        errors.append(f"课号不连续：{nums}")
    for p in lessons:
        if not (p / "README.md").exists():
            errors.append(f"{p.name} 缺 README.md")
    return len(lessons)


def check_clean() -> int:
    try:
        out = subprocess.run(
            ["git", "ls-files"], cwd=ROOT, capture_output=True, text=True, check=True
        ).stdout.splitlines()
    except Exception as exc:  # 没有 git 就跳过
        print(f"跳过洁癖检查（{exc}）")
        return 0

    bad = []
    for f in out:
        low = f.replace("\\", "/")
        if low.endswith((".log", ".jou", ".wdb", ".bit")):
            bad.append(f)
        elif "/prj/" in low or "/.Xil/" in low:
            bad.append(f)
    if bad:
        errors.append("仓库里不该跟踪的构建产物：" + ", ".join(bad[:10]))
    return len(out)




def _cells(line: str) -> int:
    """数一行的表格单元格数；`\\|` 是转义的竖线，不算分隔符。"""
    s = line.strip().replace("\\|", "")
    return s.count("|") - 1


def check_tables() -> int:
    """markdown 表格列数校验：同表各行必须与表头列数一致。"""
    n = 0
    for md in ROOT.rglob("*.md"):
        if ".git" in md.parts:
            continue
        expect = None
        for i, raw in enumerate(md.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            line = raw.strip()
            if line.startswith("|") and line.endswith("|"):
                c = _cells(line)
                if expect is None:
                    expect = c
                elif c != expect:
                    errors.append(f"{md.relative_to(ROOT)}:{i} 表格列数 {c} != 表头 {expect}")
                n += 1
            else:
                expect = None
    return n

def main() -> int:
    n_links = check_links()
    n_lessons = check_layout()
    n_files = check_clean()
    n_rows = check_tables()

    if errors:
        print("发现 %d 个问题：" % len(errors))
        for e in errors:
            print("  -", e)
        return 1

    print(f"OK：{n_links} 条相对链接、{n_rows} 行表格、{n_lessons} 课、{n_files} 个跟踪文件")
    return 0


if __name__ == "__main__":
    sys.exit(main())
