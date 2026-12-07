# Tools

Small, self-contained tools. Each one lives in its own folder, has its own README, and runs as a single HTML file with nothing to install.

| Tool | What it does | Open |
|---|---|---|
| [CompareTool](CompareTool/) | Side-by-side file compare and 3-way merge; can serve as Git's difftool and mergetool | `CompareTool/CompareTool.cmd` |
| [Linework](Linework/) | Notepad with rich-text notes next to a drafting canvas | `Linework/linework.html` |
| [SktechFlow](SktechFlow/) | Sketchflow: write text, get flowcharts and sequence diagrams (reads Mermaid flowcharts too) | `SktechFlow/diagram-tool/index.html` |

## Conventions

- **One folder per tool.** A tool doesn't load files from another tool's folder.
- **Commit messages start with the tool**: `sketchflow: add dotted arrows`, `comparetool: fix save`. Use `repo:` for changes that affect the whole repo.
- **One tool's history:** `git log --oneline -- SktechFlow/`
- **Releases are tagged per tool:** `git tag sketchflow-v1.0.0`, `git tag comparetool-v1.2.0`
- **CI runs only for the tool that changed.** Each workflow in `.github/workflows/` is limited to its tool's folder.

## Adding a tool

1. Create `NewTool/` with the tool and a `README.md`.
2. Add a row to the table above.
3. If the tool has tests, copy `.github/workflows/sktechflow.yml` and change its folder paths.
