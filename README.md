# FileCopyTool

A small Windows tool (PowerShell + WPF) that finds files by name and extension, renames them using simple rules, and copies or moves them to a target folder. A live preview shows every change before anything happens.

## Features

- **Search** recursively through a source folder
  - Search terms: *all* terms must appear in the file name
  - Filter by file extension (`pdf, jpg` or `.pdf; .jpg`)
  - Exclude files whose name contains certain terms
- **Rename** while copying
  - Name the file after its parent folder (handy when every file in its own folder is called `scan.pdf` or `cover.jpg`)
  - Remove text from the name
  - Search and replace (case-insensitive)
  - Removes invalid characters and duplicate separators automatically
  - Name collisions are numbered (`name (2).ext`) instead of overwritten
- **Copy or move**, with the folder structure either flattened or kept
- **Live preview** of the source, the new name and the target path (shows the first 200 matches)
- **Safety checks**: no overwriting of other matched source files, no clobbering on in-place renames, and a summary of copied, replaced, skipped and failed files at the end

All lists accept `,` or `;` as separators.

## Requirements

- Windows with Windows PowerShell 5.1 (or PowerShell 7 on Windows)
- .NET / WPF (preinstalled on Windows)

## Usage

Double-click `Launch.cmd`, or run:

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\FileCopyTool.ps1
```

The source and target folders default to the tool's own folder. Pick folders with **Browse**, enter filters, check the preview, then click **Copy** or **Move**.

### Example

Each folder holds one `cover.jpg`:

```
Music\Artist A - Album 1\cover.jpg
Music\Artist B - Album 2\cover.jpg
```

Extension `jpg`, search term `cover`, **Name file after parent folder** turned on. The result in the target folder:

```
Artist A - Album 1.jpg
Artist B - Album 2.jpg
```

## Build an .exe (optional)

With [ps2exe](https://github.com/MScholtes/PS2EXE):

```powershell
Install-Module ps2exe -Scope CurrentUser
Invoke-ps2exe .\FileCopyTool.ps1 .\FileCopyTool.exe -noConsole -STA -title 'FileCopyTool'
```

The exe uses its own folder as the default source folder.

## Tests

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\FileCopyTool.Tests.ps1
```

The tests cover the renaming rules, batch execution (copy, move, conflicts) and the WPF layout at several window sizes.
