$ErrorActionPreference = 'Stop'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'FileCopyTool.ps1'), [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw ($parseErrors -join "`n") }

foreach ($helper in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
    . ([scriptblock]::Create($helper.Extent.Text))
}
function Invoke-DoEvents {}
function Assert-Equal($actual, $expected) {
    if ($actual -cne $expected) { throw "Expected [$expected], got [$actual]" }
}

Assert-Equal (Get-NewBaseName folder 'OLD-old' $false @() old new) 'new-new'
Assert-Equal (Get-NewBaseName folder 'old-name' $false @() '' new) 'old-name'
Assert-Equal (Get-NewBaseName folder 'old-name' $false @() old '') 'name'
Assert-Equal (Get-NewBaseName folder 'a[1]-a[1]' $false @() 'a[1]' 'x$1$$') 'x$1$$-x$1$$'
Assert-Equal (Get-NewBaseName 'old-folder' original $true @('folder') old new) 'new'
Assert-Equal (Get-NewBaseName folder old $false @() old '') old
Assert-Equal (Get-NewBaseName folder 'old name' $false @() 'old ' 'new ') 'new name'
Assert-Equal (Get-NewBaseName folder 'a,b;c' $false @() ',b;' '-') 'a-c'
Assert-Equal (Get-NewBaseName folder old $false @() old 'new\name') 'newname'

$loop = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.ForStatementAst] -and $node.Extent.Text.Contains('$p = $script:Plan[$i]') }, $true)
if (-not $loop) { throw 'Batch execution loop not found.' }
$execute = [scriptblock]::Create($loop.Extent.Text)
$root = Join-Path ([IO.Path]::GetTempPath()) ('FileCopyTool-tests-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($root)
try {
    $nested = Join-Path $root 'nested'
    [void][IO.Directory]::CreateDirectory($nested)
    foreach ($relative in @('old-one.TXT', 'old-two.txt', 'old-conflict.txt', 'new-conflict.txt', 'steady.txt', 'nested\old-three.txt')) {
        [IO.File]::WriteAllText((Join-Path $root $relative), $relative)
    }
    $matched = @(Get-MatchingFiles $root (Split-List 'OLD; one') @() @())
    Assert-Equal $matched.Count 1
    Assert-Equal $matched[0].Name 'old-one.TXT'
    Assert-Equal @(Get-MatchingFiles $root (Split-List 'ONE; steady') @() @()).Count 0
    Assert-Equal @(Get-MatchingFiles $root @('old') @() @('one', 'two')).Count 2
    $files = @(Get-MatchingFiles $root @() @('.txt') @('new-conflict'))
    $script:Plan = @(Get-CopyPlan $files $root $root $false $true @() old new)
    Assert-Equal ($script:Plan | Where-Object { $_.Display -eq 'old-one.TXT' }).NewName 'new-one.TXT'
    $duplicatePlan = @(Get-CopyPlan @((Get-Item -LiteralPath (Join-Path $root 'old-one.TXT')), (Get-Item -LiteralPath (Join-Path $root 'old-two.txt'))) $root $root $true $false @())
    Assert-Equal $duplicatePlan[1].NewName ($duplicatePlan[0].NewName -replace '\.TXT$', ' (2).txt')
    $move = $true
    $done = 0
    $replaced = 0
    $skipped = 0
    $errors = New-Object System.Collections.Generic.List[string]
    $sources = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($item in $script:Plan) { [void]$sources.Add($item.Source) }
    $ui = @{ Progress = [pscustomobject]@{ Value = 0 }; TxtStatus = [pscustomobject]@{ Text = '' } }
    $total = $script:Plan.Count
    . $execute
    Assert-Equal $done 3
    Assert-Equal $replaced 0
    Assert-Equal $errors.Count 1
    Assert-Equal ([IO.File]::ReadAllText((Join-Path $root 'new-conflict.txt'))) 'new-conflict.txt'
    Assert-Equal ([IO.File]::ReadAllText((Join-Path $root 'old-conflict.txt'))) 'old-conflict.txt'
    foreach ($pair in @(@('new-one.TXT', 'old-one.TXT'), @('new-two.txt', 'old-two.txt'), @('nested\new-three.txt', 'nested\old-three.txt'))) {
        Assert-Equal ([IO.File]::ReadAllText((Join-Path $root $pair[0]))) $pair[1]
        Assert-Equal (Test-Path -LiteralPath (Join-Path $root $pair[1])) $false
    }
    Assert-Equal ([IO.File]::ReadAllText((Join-Path $root 'steady.txt'))) 'steady.txt'

    $script:Plan = @([pscustomobject]@{ Source = (Join-Path $root 'old-conflict.txt'); Target = (Join-Path $root 'new-conflict.txt'); Display = 'old-conflict.txt' })
    $sources.Clear()
    [void]$sources.Add($script:Plan[0].Target)
    $errors.Clear()
    $total = 1
    . $execute
    Assert-Equal $errors.Count 1
    Assert-Equal ($errors[0] -like '*another matched source*') $true
    Assert-Equal ([IO.File]::ReadAllText($script:Plan[0].Target)) 'new-conflict.txt'

    $sources.Clear()
    $errors.Clear()
    $move = $false
    . $execute
    Assert-Equal $errors.Count 0
    Assert-Equal ([IO.File]::ReadAllText($script:Plan[0].Target)) 'old-conflict.txt'
    Assert-Equal (Test-Path -LiteralPath $script:Plan[0].Source) $true

    $move = $true
    $script:Plan[0].Target = Join-Path $nested 'existing.txt'
    [IO.File]::WriteAllText($script:Plan[0].Target, 'existing')
    . $execute
    Assert-Equal $errors.Count 0
    Assert-Equal ([IO.File]::ReadAllText($script:Plan[0].Target)) 'old-conflict.txt'
    Assert-Equal (Test-Path -LiteralPath $script:Plan[0].Source) $false

    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    $xamlAssignment = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq '[xml]$xaml' }, $true)
    . ([scriptblock]::Create($xamlAssignment.Extent.Text))
    if ($ast.Extent.Text -notmatch '\[FileCopyFolderPicker\]::Show') { throw 'Native Explorer folder picker is not wired to Browse.' }
    $window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
    Assert-Equal $window.FontFamily.Source 'Segoe UI'
    Assert-Equal $window.FindResource('Accent').Color.ToString() '#FF087F8C'
    Assert-Equal $window.FindName('BtnSource').Content 'Browse'
    Assert-Equal $window.FindName('BtnTarget').Content 'Browse'
    Assert-Equal ([string]$window.FindName('BtnSource').Tag) ([string][char]0xE8B7)
    $window.Opacity = 0
    $window.ShowActivated = $false
    $window.ShowInTaskbar = $false
    $window.Show()
    foreach ($size in @(@(940, 800), @(760, 760), @(700, 600))) {
        $window.Width = $size[0]
        $window.Height = $size[1]
        $window.Measure((New-Object Windows.Size($size[0], $size[1])))
        $window.Arrange((New-Object Windows.Rect(0, 0, $size[0], $size[1])))
        $window.UpdateLayout()
        foreach ($controlName in @('TxtReplace', 'TxtReplaceWith', 'BtnRun', 'LstPreview')) {
            $control = $window.FindName($controlName)
            if (-not $control -or $control.ActualHeight -le 0 -or $control.ActualWidth -le 0) { throw "Control not laid out: $controlName" }
            $position = $control.TranslatePoint((New-Object Windows.Point(0, 0)), $window)
            if ($position.Y -lt 0 -or ($position.Y + $control.ActualHeight) -gt $size[1]) { throw "Control outside window: $controlName" }
        }
    }
    $window.Close()
    "PASS: PowerShell $($PSVersionTable.PSVersion): replacement, batch rename, conflict protection, copy/move regression, and WPF layout"
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}