# Reading-hp

Reading-hp is a Codex skill for creating conservative, spoiler-safe reading-hint EPUB editions.

## Upload To GitHub

This simple upload package only needs two files:

- `README.md`
- `install.sh`

Create a public GitHub repository named `reading-hp`, then upload these two files through the GitHub web UI.

## One-Line Install

After upload, replace `YOUR_GITHUB_USERNAME` with your GitHub username:

```bash
curl -fsSL https://raw.githubusercontent.com/YOUR_GITHUB_USERNAME/reading-hp/main/install.sh | bash
```

Restart Codex after installing.

## What The Installer Creates

The installer writes the full skill into:

```text
~/.codex/skills/reading-hp/
  SKILL.md
  agents/openai.yaml
  references/hint-plan-schema.md
  scripts/apply_epub_hints.py
```

## Notes

Reading-hp only supports EPUB input. It outputs EPUB, inserts conservative non-spoiler hints, and validates that removing hints restores the original XHTML exactly.
