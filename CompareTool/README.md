# CompareTool

Compare files side by side, and resolve merges three ways. CompareTool is a single HTML file.

## Use

- Run `CompareTool.cmd`. It opens CompareTool in its own Edge app window, or in your default browser if Edge isn't found.
- **As Git's merge and diff tool:** `CompareTool-git.ps1` serves the page on localhost and writes the result back to Git. Its header has the one-time `git config` setup.

## Test

```powershell
powershell -NoProfile -File CompareTool\tests\Test-CompareTool.ps1
```

This checks three things:
- the Git bridge script parses;
- its merge protocol works: the access token is enforced, the three files are served, MERGED is saved, and the exit codes Git relies on are correct;
- the page loads a Git diff session in headless Edge or Chrome.

The same test runs on GitHub, on Windows, for every push that changes this folder (`.github/workflows/comparetool.yml`).

## Moving this folder

The setup refers to the script at `C:/Programme/Tools/CompareTool/CompareTool-git.ps1`. Keep this folder's name and location, or update that `git config` entry if you move it.
