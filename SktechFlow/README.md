# Sketchflow

Write text, get a diagram. Sketchflow is a single HTML file with no dependencies.

- **Flowcharts:**
  - shapes, arrows and edge labels;
  - groups and nested subgraphs, each subgraph with its own `direction`;
  - orthogonal (right-angled) routing.
- **Sequence diagrams:** participants, notes, `loop`/`alt`/`opt` frames and activations.
- **Mermaid:** if the first line is `flowchart TB` or `graph LR`, Mermaid flowchart syntax is read.
- **Export:** SVG or PNG, or a shareable link.

## Use

Open `diagram-tool/index.html` in a browser. Pick an example from the dropdown, or start typing. The syntax cheat sheet is under the editor.

## Test

`diagram-tool/test.html` lays out every example and stress case in all four directions. It checks overlaps, orthogonal routing and edge endpoints. Pages loaded from `file://` can't reach each other, so serve the folder first:

```powershell
python -m http.server 8765 --directory SktechFlow/diagram-tool
```

Then open http://localhost:8765/test.html. The tab title shows `PASS n/n` or `FAIL`.

The same test runs on GitHub for every push that changes this folder (`.github/workflows/sktechflow.yml`).
