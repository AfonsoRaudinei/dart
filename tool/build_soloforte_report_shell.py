#!/usr/bin/env python3
"""Gera assets/html_templates/soloforte_report_shell.pptx a partir do tema Humanizado.

Uso (uma vez, ou após atualizar o .pptx fonte):
  python3 tool/build_soloforte_report_shell.py "/caminho/SoloForte_Humanizado_Editavel.pptx"

O pacote embute só master, layouts e tema — sem slides nem mídia de exemplo (~40 KiB).
"""

from __future__ import annotations

import re
import shutil
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
OUT_PPTX = REPO / "assets/html_templates/soloforte_report_shell.pptx"
REL_NS = "http://schemas.openxmlformats.org/package/2006/relationships"
CT_NS = "http://schemas.openxmlformats.org/package/2006/content-types"


def build_shell(source_pptx: Path, work_dir: Path) -> None:
    shutil.rmtree(work_dir, ignore_errors=True)
    work_dir.mkdir(parents=True)

    with zipfile.ZipFile(source_pptx) as zf:
        zf.extractall(work_dir)

    for p in ("ppt/slides", "ppt/media", "ppt/notesSlides"):
        target = work_dir / p
        if target.exists():
            shutil.rmtree(target)
    (work_dir / "ppt/slides").mkdir()
    (work_dir / "ppt/slides/_rels").mkdir()

    pres = work_dir / "ppt/presentation.xml"
    text = pres.read_text(encoding="utf-8")
    text = re.sub(
        r"<p:sldIdLst>.*?</p:sldIdLst>", "<p:sldIdLst/>", text, flags=re.S
    )
    pres.write_text(text, encoding="utf-8")

    rels_path = work_dir / "ppt/_rels/presentation.xml.rels"
    root = ET.parse(rels_path).getroot()
    for rel in list(root):
        tgt = rel.attrib.get("Target", "")
        if tgt.startswith("slides/") or tgt.startswith("notesSlides/"):
            root.remove(rel)
    ET.ElementTree(root).write(rels_path, encoding="UTF-8", xml_declaration=True)

    ct_path = work_dir / "[Content_Types].xml"
    ct = ET.parse(ct_path).getroot()
    for el in list(ct):
        pn = el.attrib.get("PartName", "")
        if "/ppt/slides/slide" in pn or "/ppt/notesSlides/" in pn:
            ct.remove(el)
    ET.ElementTree(ct).write(ct_path, encoding="UTF-8", xml_declaration=True)

    OUT_PPTX.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(OUT_PPTX, "w", zipfile.ZIP_DEFLATED) as zout:
        for f in sorted(work_dir.rglob("*")):
            if f.is_file():
                zout.write(f, f.relative_to(work_dir).as_posix())


def main() -> None:
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        sys.exit(1)
    source = Path(sys.argv[1]).expanduser()
    if not source.is_file():
        print(f"Arquivo não encontrado: {source}", file=sys.stderr)
        sys.exit(1)
    build_shell(source, Path("/tmp/soloforte_report_shell_build"))
    print(f"Gerado {OUT_PPTX} ({OUT_PPTX.stat().st_size} bytes)")


if __name__ == "__main__":
    main()