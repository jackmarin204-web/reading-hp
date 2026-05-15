#!/usr/bin/env bash
set -euo pipefail

DEST="${CODEX_HOME:-$HOME/.codex}/skills/reading-hp"

if [ -e "$DEST" ]; then
  echo "Reading-hp is already installed at: $DEST" >&2
  echo "Remove that directory first if you want to reinstall." >&2
  exit 1
fi

mkdir -p "$DEST/agents" "$DEST/references" "$DEST/scripts"

cat > "$DEST/SKILL.md" <<'READING_HP_SKILL_MD'
---
name: reading-hp
description: Use when the user provides an EPUB and asks for a spoiler-safe reading-hint edition, annotated ebook, confusing-name guide, timeline/POV markers, or a final EPUB with non-spoiler prompts inserted into the text. This skill only supports EPUB input and always outputs EPUB.
---

# Reading-hp

## Purpose

Create a new EPUB that adds conservative, non-spoiler reading hints for difficult books while preserving the source text exactly. Use this for EPUB-only workflows where the reader needs help with names, aliases, relationships already revealed, point-of-view changes, time shifts, dreams, memories, nested voices, or fragmented chronology.

## Hard Constraints

- Support EPUB input only. If the user provides PDF, MOBI, AZW3, TXT, DOCX, screenshots, or a web page, ask for an EPUB.
- Never overwrite the source EPUB. Output a new `*-阅读提示版.epub` or similarly clear filename.
- Do not edit, rewrite, correct, summarize, modernize, translate, or reorder the original text.
- Every inserted hint must be removable as a self-contained fragment. After removing all hint fragments, each edited XHTML file must match the original exactly.
- Use conservative spoiler policy even when the user provides full plot notes: do not reveal a fact before the book has revealed it.
- Final output must be EPUB.

## Spoiler Policy

Allowed before a reveal:

- Structural navigation: `这里转入童年回忆`, `叙述焦点切到神父`, `接下来是墓中低语`.
- Neutral recurrence cues: `这个名字稍后会反复出现`, `先记住这个名字即可`.
- Already-visible facts: if the same paragraph states `我是你的父亲`, an inline hint may say `父亲`.
- Alias hints only after the text itself has made the alias safe, or when the alias is a direct translation/orthographic variant already visible nearby.

Forbidden before a reveal:

- Death status, ghost status, killer/victim facts, hidden parentage, secret relationships, final outcomes, motives revealed later, or any "actually/其实/后来/最终" explanation.
- Interpretive summaries that solve ambiguity the novel is still preserving.
- Hints copied from user notes when the corresponding fact has not yet appeared in the source text.

When uncertain, write a structural hint instead of an identity hint, or skip the hint.

## Workflow

1. **Inspect the EPUB.** Unzip to a workspace folder, locate `META-INF/container.xml`, the OPF package, manifest, spine order, CSS files, and XHTML chapter files.
2. **Read in spine order.** Identify paragraph boundaries, chapter/fragment breaks, named entities, aliases, and voice/time transitions.
3. **Build a reveal ledger.** For each planned hint, note what the source has revealed before that insertion point. User-supplied notes are reference material, not permission to spoil.
4. **Create a hint plan JSON.** Follow `references/hint-plan-schema.md`. Prefer 20-80 hints for a novel unless the user asks for denser help.
5. **Apply hints with the bundled script.**

```bash
python3 /path/to/reading-hp/scripts/apply_epub_hints.py input.epub hint-plan.json --output output.epub
```

6. **Validate.** Require all of the following before final delivery:
   - `unzip -t output.epub` succeeds.
   - First ZIP entry is `mimetype` and it is stored, not deflated.
   - Script reports that removing inserted hint fragments restores the original XHTML exactly.
   - XHTML parses after normalizing common legacy entities such as `&nbsp;` to `&#160;`.

## Hint Style

Use short Chinese hints by default when the source text is Chinese. Keep hints quiet and functional.

Inline examples:

- `（提示：叙述者“我”的全名）`
- `（提示：半月庄管家）`
- `（提示：先记住这个名字即可）`

Block examples:

- `【阅读提示：这里突然切到佩德罗童年/少年时期的记忆；“他”不再是胡安。】`
- `【阅读提示：接下来多是空村里的旧人声片段，不必立刻追清每个姓名。】`
- `【阅读提示：回到墓中对话；后文会在低语、回忆和往事之间切换。】`

Avoid long commentary. Do not add footnotes unless the user explicitly asks for footnote-style hints.

## Bundled Resources

- `scripts/apply_epub_hints.py`: deterministic EPUB hint inserter and packager.
- `references/hint-plan-schema.md`: JSON schema and examples for hint plans.
READING_HP_SKILL_MD

cat > "$DEST/agents/openai.yaml" <<'READING_HP_AGENTS_OPENAI_YAML'
interface:
  display_name: "Reading-hp"
  short_description: "Create spoiler-safe hinted EPUB editions"
  default_prompt: "Use $reading-hp to add conservative, spoiler-safe reading hints to this EPUB and output a new EPUB."
READING_HP_AGENTS_OPENAI_YAML

cat > "$DEST/references/hint-plan-schema.md" <<'READING_HP_REFERENCES_HINT-PLAN-SCHEMA_MD'
# Hint Plan Schema

Use this JSON file as the contract between the AI reading pass and `scripts/apply_epub_hints.py`.

## Top-Level Shape

```json
{
  "metadata": {
    "book": "Optional title",
    "language": "zh-CN",
    "policy": "conservative-no-spoilers"
  },
  "hints": [
    {
      "id": "h001",
      "file": "OEBPS/Text/chapter01.xhtml",
      "kind": "block",
      "placement": "before",
      "anchor": "<p>从屋檐滴下的水把庭院里的沙土滴成一个个小孔。",
      "text": "这里突然切到佩德罗童年/少年时期的记忆；“他”不再是胡安。"
    },
    {
      "id": "h002",
      "file": "OEBPS/Text/chapter01.xhtml",
      "kind": "inline",
      "placement": "after",
      "anchor": "富尔戈尔·塞达诺",
      "occurrence": 1,
      "text": "半月庄管家"
    }
  ]
}
```

## Fields

- `hints`: required list.
- `id`: optional stable identifier for diagnostics.
- `file`: required EPUB-internal path to the XHTML file, such as `OEBPS/Text/chapter01.xhtml`. Must not be absolute and must not contain `..`.
- `kind`: `block` or `inline`.
- `placement`: `before` or `after`.
- `anchor`: exact string to find in the XHTML file.
- `occurrence`: optional 1-based occurrence number. Omit it when the anchor is unique; the script will fail if an omitted anchor is non-unique.
- `text`: hint text without wrapper punctuation. The script escapes it and wraps it as either:
  - block: `<p class="reader-hint-block">【阅读提示：...】</p>`
  - inline: `<span class="reader-hint">（提示：...）</span>`

## Planning Rules

- Prefer `block` hints for time, voice, dream, memory, grave-dialogue, or chapter-like transitions.
- Prefer `inline` hints for already-revealed identity, role, alias, or confusing full names.
- Do not use `anchor` strings that span too much text. A short full paragraph opening or a unique name occurrence is usually best.
- Use `occurrence` for repeated names only after checking the exact occurrence in the XHTML.
- Keep hint text short. If a hint needs more than one sentence, it is probably too explanatory or spoiler-prone.

## Spoiler Review Checklist

Before applying the plan, check every hint:

- Could a first-time reader know this from text at or before the insertion point?
- Does it reveal death, ghost status, hidden kinship, a murderer, a later relationship, a motive, or the ending?
- Does it collapse an ambiguity the book is intentionally maintaining?
- Is a structural hint enough instead?

If any answer is risky, rewrite the hint conservatively or remove it.
READING_HP_REFERENCES_HINT-PLAN-SCHEMA_MD

cat > "$DEST/scripts/apply_epub_hints.py" <<'READING_HP_SCRIPTS_APPLY_EPUB_HINTS_PY'
#!/usr/bin/env python3
from __future__ import annotations

import argparse
import html
import json
import shutil
import sys
import tempfile
import zipfile
from pathlib import Path, PurePosixPath
from xml.etree import ElementTree as ET


DEFAULT_CSS = """
/* Reading-hp spoiler-safe hints. */
.reader-hint {
  color: #735b00;
  font-size: 0.86em;
  font-style: normal;
}
.reader-hint-block {
  margin: 0.75em 0;
  padding: 0.35em 0.65em;
  border-left: 0.22em solid #b08a00;
  background: #fff8d8;
  color: #5c4700;
  font-size: 0.88em;
  line-height: 1.55;
}
"""


XHTML_NS = "http://www.w3.org/1999/xhtml"
CONTAINER_NS = "urn:oasis:names:tc:opendocument:xmlns:container"
OPF_NS = "http://www.idpf.org/2007/opf"


def fail(message: str) -> None:
    print(f"[ERROR] {message}", file=sys.stderr)
    raise SystemExit(1)


def read_text(path: Path) -> str:
    return path.read_bytes().decode("utf-8")


def write_text(path: Path, text: str) -> None:
    path.write_bytes(text.encode("utf-8"))


def safe_internal_path(value: str) -> PurePosixPath:
    path = PurePosixPath(value)
    if path.is_absolute() or ".." in path.parts:
        fail(f"Unsafe EPUB internal path: {value}")
    return path


def locate_opf(root: Path) -> Path:
    container_path = root / "META-INF" / "container.xml"
    if not container_path.exists():
        fail("META-INF/container.xml not found")
    tree = ET.parse(container_path)
    rootfile = tree.find(f".//{{{CONTAINER_NS}}}rootfile")
    if rootfile is None:
        fail("No rootfile entry found in container.xml")
    full_path = rootfile.attrib.get("full-path")
    if not full_path:
        fail("rootfile entry has no full-path")
    return root / safe_internal_path(full_path)


def parse_opf(epub_root: Path, opf_path: Path) -> tuple[list[str], list[str]]:
    tree = ET.parse(opf_path)
    package = tree.getroot()
    manifest = {}
    css_items = []
    for item in package.findall(f".//{{{OPF_NS}}}manifest/{{{OPF_NS}}}item"):
        item_id = item.attrib.get("id")
        href = item.attrib.get("href")
        media_type = item.attrib.get("media-type", "")
        if not item_id or not href:
            continue
        full = (opf_path.parent / safe_internal_path(href)).resolve().relative_to(epub_root.resolve())
        full_name = full.as_posix()
        manifest[item_id] = full_name
        if media_type == "text/css":
            css_items.append(full_name)

    spine_files = []
    for itemref in package.findall(f".//{{{OPF_NS}}}spine/{{{OPF_NS}}}itemref"):
        idref = itemref.attrib.get("idref")
        if idref in manifest:
            path = manifest[idref]
            if path.lower().endswith((".xhtml", ".html", ".htm")):
                spine_files.append(path)
    return spine_files, css_items


def nth_index(text: str, needle: str, occurrence: int | None) -> int:
    if not needle:
        fail("Anchor cannot be empty")
    if occurrence is None:
        count = text.count(needle)
        if count != 1:
            fail(f"Anchor must be unique when occurrence is omitted; found {count}: {needle[:90]!r}")
        return text.index(needle)
    if occurrence < 1:
        fail("occurrence must be a 1-based positive integer")
    start = -1
    for _ in range(occurrence):
        start = text.find(needle, start + 1)
        if start == -1:
            fail(f"Anchor occurrence {occurrence} not found: {needle[:90]!r}")
    return start


def hint_fragment(kind: str, hint_text: str, newline: str) -> str:
    escaped = html.escape(hint_text, quote=False)
    if kind == "inline":
        return f'<span class="reader-hint">（提示：{escaped}）</span>'
    if kind == "block":
        return f'<p class="reader-hint-block">【阅读提示：{escaped}】</p>{newline}'
    fail(f"Unsupported hint kind: {kind}")


def apply_hint(text: str, hint: dict, newline: str) -> tuple[str, str]:
    kind = hint.get("kind")
    placement = hint.get("placement", "after" if kind == "inline" else "before")
    anchor = hint.get("anchor")
    hint_text = hint.get("text")
    occurrence = hint.get("occurrence")

    if kind not in {"inline", "block"}:
        fail(f"Hint {hint.get('id', '<unnamed>')} has invalid kind: {kind}")
    if placement not in {"before", "after"}:
        fail(f"Hint {hint.get('id', '<unnamed>')} has invalid placement: {placement}")
    if not isinstance(anchor, str):
        fail(f"Hint {hint.get('id', '<unnamed>')} is missing a string anchor")
    if not isinstance(hint_text, str) or not hint_text.strip():
        fail(f"Hint {hint.get('id', '<unnamed>')} is missing non-empty text")
    if occurrence is not None and not isinstance(occurrence, int):
        fail(f"Hint {hint.get('id', '<unnamed>')} occurrence must be an integer")

    index = nth_index(text, anchor, occurrence)
    fragment = hint_fragment(kind, hint_text.strip(), newline)
    insert_at = index if placement == "before" else index + len(anchor)
    return text[:insert_at] + fragment + text[insert_at:], fragment


def load_plan(path: Path) -> list[dict]:
    try:
        plan = json.loads(read_text(path))
    except json.JSONDecodeError as exc:
        fail(f"Invalid JSON hint plan: {exc}")
    hints = plan.get("hints") if isinstance(plan, dict) else None
    if not isinstance(hints, list):
        fail("Hint plan must be an object with a 'hints' list")
    return hints


def append_css(root: Path, css_items: list[str]) -> tuple[Path | None, str | None]:
    if not css_items:
        print("[WARN] No CSS file found in OPF manifest; hints will rely on reader defaults.")
        return None, None
    css_path = root / css_items[0]
    original = read_text(css_path)
    if ".reader-hint" in original or ".reader-hint-block" in original:
        return css_path, None
    newline = "\r\n" if "\r\n" in original else "\n"
    fragment = newline + DEFAULT_CSS.strip("\n").replace("\n", newline) + newline
    write_text(css_path, original + fragment)
    if read_text(css_path).replace(fragment, "") != original:
        fail("CSS preservation check failed")
    return css_path, fragment


def package_epub(source_dir: Path, output_epub: Path) -> None:
    mimetype = source_dir / "mimetype"
    if not mimetype.exists():
        fail("EPUB mimetype file not found")
    output_epub.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output_epub, "w") as zf:
        zf.write(mimetype, "mimetype", compress_type=zipfile.ZIP_STORED)
        for path in sorted(source_dir.rglob("*")):
            if path.is_dir() or path == mimetype:
                continue
            zf.write(path, path.relative_to(source_dir).as_posix(), compress_type=zipfile.ZIP_DEFLATED)


def validate_epub_zip(output_epub: Path) -> None:
    with zipfile.ZipFile(output_epub) as zf:
        bad = zf.testzip()
        if bad:
            fail(f"Zip integrity check failed at {bad}")
        infos = zf.infolist()
        if not infos:
            fail("Output EPUB has no entries")
        first = infos[0]
        if first.filename != "mimetype" or first.compress_type != zipfile.ZIP_STORED:
            fail("EPUB mimetype must be the first ZIP entry and stored uncompressed")


def main() -> None:
    parser = argparse.ArgumentParser(description="Apply spoiler-safe reading hints to an EPUB.")
    parser.add_argument("epub", type=Path, help="Input EPUB path")
    parser.add_argument("plan", type=Path, help="Hint plan JSON path")
    parser.add_argument("--output", type=Path, help="Output EPUB path")
    parser.add_argument("--keep-workdir", type=Path, help="Keep extracted files in this directory")
    args = parser.parse_args()

    input_epub = args.epub.resolve()
    plan_path = args.plan.resolve()
    if input_epub.suffix.lower() != ".epub":
        fail("Reading-hp only supports .epub input")
    if not input_epub.exists():
        fail(f"Input EPUB not found: {input_epub}")
    if not plan_path.exists():
        fail(f"Hint plan not found: {plan_path}")

    output_epub = args.output or (Path.cwd() / f"{input_epub.stem}-阅读提示版.epub")
    output_epub = output_epub.resolve()

    hints = load_plan(plan_path)
    temp_context = None
    if args.keep_workdir:
        workdir = args.keep_workdir.resolve()
        if workdir.exists():
            shutil.rmtree(workdir)
        workdir.mkdir(parents=True)
    else:
        temp_context = tempfile.TemporaryDirectory(prefix="reading-hp-")
        workdir = Path(temp_context.name)

    try:
        with zipfile.ZipFile(input_epub) as zf:
            zf.extractall(workdir)

        opf_path = locate_opf(workdir)
        spine_files, css_items = parse_opf(workdir, opf_path)
        if not spine_files:
            print("[WARN] No spine XHTML files found; proceeding with explicit plan file paths only.")

        originals: dict[str, str] = {}
        fragments: dict[str, list[str]] = {}

        for hint in hints:
            raw_file = hint.get("file")
            if not isinstance(raw_file, str):
                fail(f"Hint {hint.get('id', '<unnamed>')} is missing file")
            internal = safe_internal_path(raw_file).as_posix()
            target = workdir / internal
            if not target.exists():
                fail(f"Hint target file not found in EPUB: {internal}")
            if target.suffix.lower() not in {".xhtml", ".html", ".htm"}:
                fail(f"Hint target is not an XHTML/HTML file: {internal}")
            if internal not in originals:
                originals[internal] = read_text(target)
                fragments[internal] = []
            current = read_text(target)
            newline = "\r\n" if "\r\n" in current else "\n"
            updated, fragment = apply_hint(current, hint, newline)
            write_text(target, updated)
            fragments[internal].append(fragment)

        for internal, original in originals.items():
            modified = read_text(workdir / internal)
            stripped = modified
            for fragment in fragments[internal]:
                stripped = stripped.replace(fragment, "", 1)
            if stripped != original:
                fail(f"Preservation check failed for {internal}")
            print(f"[OK] Preservation check passed: {internal} ({len(fragments[internal])} hints)")

        append_css(workdir, css_items)
        package_epub(workdir, output_epub)
        validate_epub_zip(output_epub)
        print(f"[OK] Wrote {output_epub}")
        print(f"[OK] Hints inserted: {sum(len(v) for v in fragments.values())}")
        if args.keep_workdir:
            print(f"[OK] Kept workdir: {workdir}")
    finally:
        if temp_context is not None:
            temp_context.cleanup()


if __name__ == "__main__":
    main()
READING_HP_SCRIPTS_APPLY_EPUB_HINTS_PY

chmod +x "$DEST/scripts/apply_epub_hints.py"

echo "Reading-hp installed at: $DEST"
echo "Restart Codex to pick up the new skill."
