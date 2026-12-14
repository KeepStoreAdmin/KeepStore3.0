[CmdletBinding()]
param(
    [string]$RepositoryRoot
)
# SITE-DB-CONN-LEAK-1A: static gate. In the storefront pages listed below every MySqlConnection
# that a method opens must be closed on every path: either it is created by a Using statement,
# or the method has a Try whose try-section contains X.Open() and whose Finally closes X
# (Close or Dispose), with a local X declared OUTSIDE that Try (a local declared inside the Try
# is not visible in the Finally, where the name resolves to a class field instead).
$ErrorActionPreference = 'Stop'
if (-not $RepositoryRoot) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }

$files = @('registrazione.aspx.vb', 'Page.master.vb', 'articoli.aspx.vb', 'carrello.aspx.vb', 'wishlist.aspx.vb')
# Methods outside the perimeter of the task (Coupon/Groupon STANDBY): listed, not checked.
$excluded = @{
    'carrello.aspx.vb' = @('ExecuteQueryGetDataReader')
}

function Get-Methods([string[]]$lines) {
    $methods = @(); $current = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($null -eq $current -and $t -match '^(?:(?:Public|Private|Protected|Friend|Shared|Overrides|Overridable|Overloads|Shadows|Async|Static)\s+)*(Sub|Function)\s+([A-Za-z_][A-Za-z0-9_]*)') {
            if ($t -notmatch '^\s*(Declare|Delegate)\b') { $current = [pscustomobject]@{ Name = $Matches[2]; Start = $i; End = -1; Kind = $Matches[1] } }
            continue
        }
        if ($null -ne $current -and $t -match ('^End\s+' + $current.Kind + '\b')) { $current.End = $i; $methods += $current; $current = $null }
    }
    return $methods
}

function Strip-Comment([string]$line) {
    $inString = $false
    for ($k = 0; $k -lt $line.Length; $k++) {
        $c = $line[$k]
        if ($c -eq '"') { $inString = -not $inString; continue }
        if (-not $inString -and $c -eq "'") { return $line.Substring(0, $k) }
    }
    return $line
}

$failures = New-Object System.Collections.Generic.List[string]
$checked = 0
foreach ($file in $files) {
    $path = Join-Path $RepositoryRoot $file
    if (-not (Test-Path -LiteralPath $path)) { $failures.Add("$file : file missing"); continue }
    $lines = @(Get-Content -LiteralPath $path | ForEach-Object { Strip-Comment $_ })
    $methods = Get-Methods $lines

    # class-level MySqlConnection fields (declared outside every method)
    $inMethod = New-Object bool[] $lines.Count
    foreach ($m in $methods) { for ($i = $m.Start; $i -le $m.End; $i++) { $inMethod[$i] = $true } }
    $fields = @{}
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($inMethod[$i]) { continue }
        if ($lines[$i] -match '^\s*(?:Dim|Private|Public|Protected|Friend|Shared)\s+(?:Shared\s+)?([A-Za-z_][A-Za-z0-9_]*)\s+As\s+(?:New\s+)?(?:MySql\.Data\.MySqlClient\.)?MySqlConnection\b') { $fields[$Matches[1].ToLowerInvariant()] = $i + 1 }
    }

    foreach ($m in $methods) {
        if ($excluded.ContainsKey($file) -and ($excluded[$file] -contains $m.Name)) { continue }
        # Try structure: stack of frames; for each line remember the frames whose try-section contains it.
        $tries = @(); $stack = New-Object System.Collections.Generic.List[object]
        $lineFrames = @{}
        for ($i = $m.Start + 1; $i -lt $m.End; $i++) {
            $t = $lines[$i].Trim()
            if ($t -match '^Try\s*$') { $frame = [pscustomobject]@{ Id = $tries.Count; Section = 'try'; FinallyLines = New-Object System.Collections.Generic.List[int]; TryLines = New-Object System.Collections.Generic.List[int] }; $tries += $frame; $stack.Add($frame); continue }
            if ($t -match '^End\s+Try\b') { if ($stack.Count) { $stack.RemoveAt($stack.Count - 1) }; continue }
            if ($stack.Count) {
                $top = $stack[$stack.Count - 1]
                if ($t -match '^Catch\b') { $top.Section = 'catch'; continue }
                if ($t -match '^Finally\b') { $top.Section = 'finally'; continue }
            }
            foreach ($f in $stack) {
                if ($f.Section -eq 'try') { $f.TryLines.Add($i) }
                elseif ($f.Section -eq 'finally') { $f.FinallyLines.Add($i) }
            }
            $lineFrames[$i] = @($stack | Where-Object { $_.Section -eq 'try' } | ForEach-Object { $_.Id })
        }

        # A class-level connection opened in this method must be closed by a Finally of the same Try.
        $localNames = @{}
        for ($i = $m.Start + 1; $i -lt $m.End; $i++) { if ($lines[$i] -match '^\s*(?:Dim|Using)\s+([A-Za-z_][A-Za-z0-9_]*)\b') { $key0 = $Matches[1].ToLowerInvariant(); if (-not $localNames.ContainsKey($key0)) { $localNames[$key0] = $i } } }
        foreach ($fieldName in @($fields.Keys)) {
            if ($localNames.ContainsKey($fieldName)) { continue }
            $escapedField = [regex]::Escape($fieldName)
            for ($o = $m.Start + 1; $o -lt $m.End; $o++) {
                if ($lines[$o] -notmatch ('(?i)(?<![A-Za-z0-9_.])(?:Me\.)?' + $escapedField + '\.Open\s*\(')) { continue }
                $checked++
                $ok = $false
                foreach ($fid in @($lineFrames[$o])) {
                    foreach ($fl in $tries[$fid].FinallyLines) { if ($lines[$fl] -match ('(?i)\b' + $escapedField + '\.(Close|Dispose)\s*\(')) { $ok = $true; break } }
                    if ($ok) { break }
                }
                if (-not $ok) { $failures.Add("${file}:$($o + 1) $($m.Name): class field '$fieldName'.Open() is not inside a Try whose Finally closes it") }
            }
        }

        for ($i = $m.Start + 1; $i -lt $m.End; $i++) {
            $line = $lines[$i]
            if ($line -notmatch 'New\s+(?:MySql\.Data\.MySqlClient\.)?MySqlConnection\b') { continue }
            if ($line -match '^\s*Using\b') { continue }
            $name = $null; $isLocal = $false; $declLine = $i
            if ($line -match '^\s*Dim\s+([A-Za-z_][A-Za-z0-9_]*)\s+As\s+New\s+') { $name = $Matches[1]; $isLocal = $true }
            elseif ($line -match '^\s*Dim\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:As\s+[A-Za-z_.]+\s*)?=\s*New\s+') { $name = $Matches[1]; $isLocal = $true }
            elseif ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*New\s+') { $name = $Matches[1]; if ($localNames.ContainsKey($name.ToLowerInvariant())) { $isLocal = $true; $declLine = $localNames[$name.ToLowerInvariant()] } }
            elseif ($line -match '^\s*Me\.([A-Za-z_][A-Za-z0-9_]*)\s*=\s*New\s+') { $name = $Matches[1] }
            if (-not $name) { $failures.Add("${file}:$($i + 1) $($m.Name): connection not assigned to a variable"); continue }
            $checked++
            $key = $name.ToLowerInvariant()

            $escaped = [regex]::Escape($name)
            $openLines = @()
            for ($j = $m.Start + 1; $j -lt $m.End; $j++) { if ($lines[$j] -match ('(?<![A-Za-z0-9_.])' + $escaped + '\.Open\s*\(')) { $openLines += $j } }
            if (-not $openLines.Count) { continue }   # never opened here: a DataAdapter opens and closes it
            foreach ($o in $openLines) {
                $ok = $false
                foreach ($fid in @($lineFrames[$o])) {
                    $frame = $tries[$fid]
                    if ($isLocal -and $frame.TryLines.Contains($declLine)) { continue }   # declared inside this Try: the Finally cannot see it
                    foreach ($fl in $frame.FinallyLines) {
                        if ($lines[$fl] -match ('(?<![A-Za-z0-9_.])' + $escaped + '\.(Close|Dispose)\s*\(')) { $ok = $true; break }
                    }
                    if ($ok) { break }
                }
                if (-not $ok) { $failures.Add("${file}:$($o + 1) $($m.Name): '$name'.Open() is not inside a Try whose Finally closes '$name'") }
            }
        }
    }
}

Write-Host ("SITE_CONNECTION_CLOSE_CHECKED=" + $checked)
Write-Host ("SITE_CONNECTION_CLOSE_FAILURES=" + $failures.Count)
foreach ($f in $failures) { Write-Host ("FAIL " + $f) }
if ($failures.Count) { exit 1 }
