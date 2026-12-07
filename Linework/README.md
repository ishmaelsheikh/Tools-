# Linework

A notepad with rich-text notes next to a drafting canvas. It is a single HTML file, and notes are kept in the browser's local storage.

## Use

Open `linework.html` in a browser.

## Test

`test.html` loads the app in a frame and uses it the way a person would: buttons, typing, find and replace, drawing a box with the mouse, Ctrl+Z / Ctrl+Y, SVG export, the theme toggle, and a reload to check that everything was saved. It also fails if the app throws any JavaScript error. Serve the folder first:

```powershell
python -m http.server 8766 --directory Linework
```

Then open http://localhost:8766/test.html. The tab title shows `PASS n/n` or `FAIL`. The test clears its own data from local storage when it finishes.

The same test runs on GitHub for every push that changes this folder (`.github/workflows/linework.yml`).
