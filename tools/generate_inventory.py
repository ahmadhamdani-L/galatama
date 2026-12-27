#!/usr/bin/env python3
"""Automated Repository Asset, Code, Schema & Tooling Inventory Generator.
Scans /Users/lelouch/galatama directly from filesystem so documentation never drifts.
Usage:
    python3 tools/generate_inventory.py            # prints JSON/text summary & updates docs/INVENTARIS_OTOMATIS.md
    python3 tools/generate_inventory.py --json     # prints machine-readable JSON to stdout
"""

from __future__ import annotations

import argparse
import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def rel_list(base: Path, pattern: str) -> list[str]:
    if not base.exists():
        return []
    return sorted(
        str(p.relative_to(ROOT)).replace(os.sep, "/")
        for p in base.rglob(pattern)
        if p.is_file() and ".godot" not in p.parts
    )


def extract_sql_tables(migration_dir: Path) -> list[str]:
    tables: list[str] = []
    seen: set[str] = set()
    rx = re.compile(r"CREATE\s+TABLE\s+IF\s+NOT\s+EXISTS\s+([a-zA-Z0-9_]+)", re.IGNORECASE)
    for sql_file in sorted(migration_dir.glob("*.up.sql")):
        txt = sql_file.read_text(encoding="utf-8", errors="ignore")
        for m in rx.finditer(txt):
            t = m.group(1)
            if t not in seen:
                seen.add(t)
                tables.append(t)
    return tables


def extract_go_packages(backend_dir: Path) -> list[str]:
    pkgs: set[str] = set()
    for go_file in backend_dir.rglob("*.go"):
        if go_file.is_file():
            pkgs.add(str(go_file.parent.relative_to(ROOT)).replace(os.sep, "/"))
    return sorted(pkgs)


def extract_godot_autoloads(project_godot: Path) -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    if not project_godot.exists():
        return out
    in_autoload = False
    for line in project_godot.read_text(encoding="utf-8", errors="ignore").splitlines():
        s = line.strip()
        if s.startswith("["):
            in_autoload = s == "[autoload]"
            continue
        if in_autoload and "=" in s:
            name, val = s.split("=", 1)
            out.append((name.strip(), val.strip().strip('"').lstrip("*")))
    return out


def collect_inventory() -> dict:
    client = ROOT / "client"
    backend = ROOT / "backend"
    migrations = backend / "migrations"
    tools_dir = ROOT / "tools"

    glb_files = rel_list(client, "*.glb")
    wav_files = rel_list(client, "*.wav")
    png_files = rel_list(client, "*.png")
    shader_files = rel_list(client, "*.gdshader")
    scene_files = rel_list(client, "*.tscn")
    gd_files = rel_list(client, "*.gd")
    tool_gd_files = rel_list(tools_dir, "*.gd")
    go_files = rel_list(backend, "*.go")
    go_test_files = [f for f in go_files if f.endswith("_test.go")]
    sql_files = rel_list(migrations, "*.sql")
    sql_tables = extract_sql_tables(migrations)
    go_packages = extract_go_packages(backend)
    autoloads = extract_godot_autoloads(client / "project.godot")

    glb_sizes_kb = {
        f: round((ROOT / f).stat().st_size / 1024.0, 1) for f in glb_files
    }
    wav_sizes_kb = {
        f: round((ROOT / f).stat().st_size / 1024.0, 1) for f in wav_files
    }

    return {
        "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "counts": {
            "glb": len(glb_files),
            "wav": len(wav_files),
            "png": len(png_files),
            "gdshader": len(shader_files),
            "tscn": len(scene_files),
            "gd_client": len(gd_files),
            "gd_tools": len(tool_gd_files),
            "go_total": len(go_files),
            "go_tests": len(go_test_files),
            "go_packages": len(go_packages),
            "sql_migrations": len(sql_files),
            "sql_tables": len(sql_tables),
            "autoloads": len(autoloads),
        },
        "total_size_mb": {
            "glb": round(sum((ROOT / f).stat().st_size for f in glb_files) / (1024 * 1024), 2),
            "wav": round(sum((ROOT / f).stat().st_size for f in wav_files) / (1024 * 1024), 2),
            "png": round(sum((ROOT / f).stat().st_size for f in png_files) / (1024 * 1024), 2),
        },
        "files": {
            "glb": glb_files,
            "wav": wav_files,
            "png": png_files,
            "gdshader": shader_files,
            "tscn": scene_files,
            "gd_client": gd_files,
            "gd_tools": tool_gd_files,
            "go_packages": go_packages,
            "sql_migrations": sql_files,
            "sql_tables": sql_tables,
            "autoloads": [{"name": n, "path": p} for n, p in autoloads],
        },
        "sizes_kb": {
            "glb": glb_sizes_kb,
            "wav": wav_sizes_kb,
        },
    }


def render_markdown(inv: dict) -> str:
    c = inv["counts"]
    sz = inv["total_size_mb"]
    lines = [
        "# Inventaris Otomatis Repositori — GALATAMA INDONESIA ONLINE",
        "",
        f"> Dihasilkan otomatis dari filesystem oleh `tools/generate_inventory.py` pada `{inv['generated_at_utc']}`.",
        "",
        "## Ringkasan Kuantitatif Aktual",
        "",
        "| Kategori | Jumlah Aktual | Total Ukuran |",
        "| --- | ---: | ---: |",
        f"| Model 3D (`.glb`) | **{c['glb']}** | {sz['glb']:.2f} MB |",
        f"| Audio (`.wav`) | **{c['wav']}** | {sz['wav']:.2f} MB |",
        f"| Tekstur / Gambar Client (`.png`) | **{c['png']}** | {sz['png']:.2f} MB |",
        f"| Shader (`.gdshader`) | **{c['gdshader']}** | — |",
        f"| Scene Godot (`.tscn`) | **{c['tscn']}** | — |",
        f"| Script Client GDScript (`.gd`) | **{c['gd_client']}** | — |",
        f"| Script Test / Tool GDScript (`tools/*.gd`) | **{c['gd_tools']}** | — |",
        f"| Autoload Godot (`project.godot`) | **{c['autoloads']}** | — |",
        f"| File Go Backend (`.go`) | **{c['go_total']}** ({c['go_tests']} test files) | — |",
        f"| Package Go | **{c['go_packages']}** | — |",
        f"| File Migrasi SQL (`.sql`) | **{c['sql_migrations']}** | — |",
        f"| Tabel PostgreSQL (`CREATE TABLE`) | **{c['sql_tables']}** | — |",
        "",
        "## Daftar Model 3D (`.glb`)",
        "",
    ]
    for f in inv["files"]["glb"]:
        lines.append(f"- `{f}` ({inv['sizes_kb']['glb'][f]} KB)")

    lines += ["", "## Daftar Audio (`.wav`)", ""]
    for f in inv["files"]["wav"]:
        lines.append(f"- `{f}` ({inv['sizes_kb']['wav'][f]} KB)")

    lines += ["", "## Daftar Shader (`.gdshader`)", ""]
    for f in inv["files"]["gdshader"]:
        lines.append(f"- `{f}`")

    lines += ["", "## Daftar Scene (`.tscn`)", ""]
    for f in inv["files"]["tscn"]:
        lines.append(f"- `{f}`")

    lines += ["", "## Daftar Autoload Godot", ""]
    for a in inv["files"]["autoloads"]:
        lines.append(f"- `{a['name']}` -> `{a['path']}`")

    lines += ["", "## Daftar Package Go Backend", ""]
    for p in inv["files"]["go_packages"]:
        lines.append(f"- `{p}`")

    lines += ["", "## Daftar Tabel PostgreSQL", ""]
    for t in inv["files"]["sql_tables"]:
        lines.append(f"- `{t}`")

    lines += ["", "## Daftar Migrasi SQL", ""]
    for m in inv["files"]["sql_migrations"]:
        lines.append(f"- `{m}`")

    lines.append("")
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate repository inventory from filesystem.")
    parser.add_argument("--json", action="store_true", help="Output JSON to stdout")
    parser.add_argument(
        "--out",
        default="docs/INVENTARIS_OTOMATIS.md",
        help="Markdown output path relative to repo root",
    )
    args = parser.parse_args()

    inv = collect_inventory()
    if args.json:
        print(json.dumps(inv, indent=2))
        return

    out_path = ROOT / args.out
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(render_markdown(inv), encoding="utf-8")
    print(f"Wrote {out_path.relative_to(ROOT)}")
    print(json.dumps(inv["counts"], indent=2))


if __name__ == "__main__":
    main()
