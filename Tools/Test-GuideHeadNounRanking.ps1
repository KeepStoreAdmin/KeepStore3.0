[CmdletBinding()]
param(
    [switch]$Lab,
    [string]$LabBase = 'https://www.taikun.it:18843/',
    [string]$LabHost = 'www.taikun.it',
    [string]$Baseline = '',
    [switch]$CaptureBaseline,
    [int]$SectorId = 2
)

# HOME-AI-GUIDE-1A. La guida "Non sai quale scegliere?" (search_suggest.aspx, mode=guided e guided2) ordina prima per codice/EAN
# (IdTier), poi per titolo che inizia con la frase o con la parola chiesta (HeadRank), poi con l'ordine di sempre: il prodotto chiesto
# viene prima degli accessori che lo citano ("PELLICOLA ... PER NOTEBOOK"). HOME-TOP-SEARCH-2A: ExactId (codice o EAN uguali) prima di IdTier; forme da
# KeepStoreSearchHeadRank.Forms; la ricerca in alto ha ora le sue chiavi (Tools/Test-TopSearchHeadRanking.ps1).
# Senza parametri: controlli sul sorgente e mutanti. Con -Lab: comportamento sul sito LAB (browser headless, sessione della HOME);
# -CaptureBaseline salva in -Baseline le risposte di oggi (header e controlli) per il confronto dopo la modifica.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fails = New-Object 'System.Collections.Generic.List[string]'
function Report([string]$Id, [bool]$Ok, [string]$Text) {
    if ($Ok) { Write-Host ('  ok   ' + $Id + ' ' + $Text) } else { Write-Host ('  FAIL ' + $Id + ' ' + $Text); $fails.Add($Id) }
}
function Get-Block([string]$Text, [string]$Header) {
    $m = [regex]::Match($Text, '(?s)' + [regex]::Escape($Header) + '.*?\r?\n    End Function')
    if ($m.Success) { return $m.Value } else { return '' }
}

function Find-SourceProblems([string]$Vb) {
    $p = New-Object 'System.Collections.Generic.List[string]'
    $head = Get-Block $Vb 'Private Function GuidedHeadProjection('
    if ($head -eq '') { $p.Add('S1 manca GuidedHeadProjection'); return , $p }
    if ($head -notmatch 'ExtractTokens\(query\)' -or $head -notmatch 'KeepStoreSearchHeadRank\.Forms\(' -or $head -match 'SearchSynonyms|ExpandSearchTokens') { $p.Add('S2 forme: prima parola e radice, mai sinonimi') }
    if ($head -notmatch 'If tokens\.Count > 0 Then') { $p.Add('S3 manca il controllo sulla lista vuota delle parole') }
    if ($head -notmatch 'EscapeLikeValue\(form\) & " %"' -or $head -notmatch 'EscapeLikeValue\(phrase\) & " %"') { $p.Add('S4 confine di parola (valore + spazio) assente o valore non protetto') }
    if ($head -notmatch 'AS IdTier' -or $head -notmatch 'AS HeadRank' -or $head -notmatch 'THEN 2 WHEN') { $p.Add('S5 proiezione IdTier/HeadRank incompleta') }
    $order = Get-Block $Vb 'Private Function BuildOrderBy('
    if ($order -notmatch '" ORDER BY ExactId DESC, IdTier DESC, HeadRank DESC, "') { $p.Add('S6 BuildOrderBy della guida non antepone ExactId, IdTier e poi HeadRank') }
    $sr = Get-Block $Vb 'Private Function BuildSearchResult('
    if ($sr -notmatch 'If guided Then sql\.Append\(GuidedHeadProjection\(parameters, query\)\)' -or $sr -notmatch 'BuildOrderBy\(filters, guided, guided, searchKeys\)') { $p.Add('S7 ricerca guidata v1: chiavi non legate a guided (la testata usa searchKeys)') }
    $g2 = Get-Block $Vb 'Private Function BuildGuided2Result('
    if ($g2 -notmatch 'GuidedHeadProjection\(parameters, query\)' -or $g2 -notmatch '0 AS IdTier, 0 AS HeadRank' -or $g2 -notmatch 'BuildOrderBy\(filters, True\)') { $p.Add('S8 guided2: chiavi assenti o ramo senza q non proiettato') }
    return , $p
}

if (-not $Lab) {
    $vb = [IO.File]::ReadAllText((Join-Path $root 'search_suggest.aspx.vb'))
    $found = Find-SourceProblems $vb
    foreach ($x in $found) { Report 'SRC' $false $x }
    if ($found.Count -eq 0) {
        Report 'SRC' $true 'sorgente: proiezione, forme, confine di parola, ordine delle chiavi, solo modi guidati'
        $mutants = @(
            @{ Id = 'MT1_CHIAVI_TOLTE'; T = $vb.Replace('" ORDER BY ExactId DESC, IdTier DESC, HeadRank DESC, "', '" ORDER BY "') },
            @{ Id = 'MT2_CHIAVI_ANCHE_HEADER'; T = $vb.Replace('BuildOrderBy(filters, guided, guided, searchKeys)', 'BuildOrderBy(filters, True, guided, searchKeys)') },
            @{ Id = 'MT3_SINONIMI'; T = $vb.Replace('Dim tokens As List(Of String) = ExtractTokens(query)', 'Dim tokens As List(Of String) = ExpandSearchTokens(ExtractTokens(query), query)') },
            @{ Id = 'MT4_SENZA_CONFINE'; T = $vb.Replace('EscapeLikeValue(form) & " %"', 'EscapeLikeValue(form) & "%"') },
            @{ Id = 'MT5_HEAD_PRIMA_DI_ID'; T = $vb.Replace('" ORDER BY ExactId DESC, IdTier DESC, HeadRank DESC, "', '" ORDER BY HeadRank DESC, ExactId DESC, IdTier DESC, "') },
            @{ Id = 'MT6_LISTA_VUOTA'; T = $vb.Replace('If tokens.Count > 0 Then', 'If True Then') }
        )
        foreach ($m in $mutants) {
            if ($m.T -eq $vb) { Report $m.Id $false 'mutante non applicato'; continue }
            Report $m.Id ((Find-SourceProblems $m.T).Count -gt 0) 'scoperto dal controllo del sorgente'
        }
    }
    if ($fails.Count -gt 0) { Write-Host ('GUIDE_HEAD_NOUN FAIL (' + $fails.Count + ')'); exit 1 }
    Write-Host 'GUIDE_HEAD_NOUN PASS'
    exit 0
}

. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$b = Start-KsBrowser -LoopbackHosts $LabHost -Width 1280 -Height 900
try {
    Open-KsUrl $b $LabBase
    function Get-Guide([string]$Query) {
        $url = $LabBase + 'search_suggest.aspx?' + $Query
        $js = '(async function(){var r=await fetch(' + (ConvertTo-Json $url -Compress) + ',{credentials:"same-origin"});var j={};try{j=await r.json();}catch(e){}return JSON.stringify({s:r.status,i:(j.suggestions||[]).map(function(x){return {id:String(x.id)+"/"+String(x.tcId||x.TCId||""),t:String(x.title||""),c:String(x.category||"")};})});})()'
        return (Invoke-KsJs $b $js | ConvertFrom-Json)
    }
    function Q([string]$Mode, [string]$Text, [string]$Extra = '') { return 'mode=' + $Mode + '&q=' + [Uri]::EscapeDataString($Text) + '&limit=6' + $Extra }
    function Test-Heads([object[]]$Items, [string[]]$Forms) {
        if ($Items.Count -lt 3) { return $false }
        foreach ($it in $Items) {
            $t = $it.t.Trim().ToLowerInvariant()
            if (-not ($Forms | Where-Object { $t -eq $_ -or $t.StartsWith($_ + ' ') })) { return $false }
        }
        return $true
    }
    function Short([object[]]$Items) { return (($Items | ForEach-Object { $_.t.Substring(0, [Math]::Min(28, $_.t.Length)) }) -join ' | ') }

    $controls = @('monitor', 'smartphone', 'hard disk', 'toner')
    if ($CaptureBaseline) {
        $snap = @{}
        foreach ($c in $controls) { $snap['guided:' + $c] = Get-Guide (Q 'guided' $c) }
        $snap['header:notebook'] = Get-Guide ('q=notebook&limit=8')
        $snap['header:stampante'] = Get-Guide ('q=stampante&limit=8')
        [IO.File]::WriteAllText($Baseline, ($snap | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false)))
        Write-Host ('baseline salvata in ' + $Baseline)
        return
    }

    $targets = @(
        @{ Q = 'notebook'; F = @('notebook') }, @{ Q = 'stampante'; F = @('stampante', 'stampanti', 'stampanta', 'stampanto') },
        @{ Q = 'tablet'; F = @('tablet') }, @{ Q = 'cuffie'; F = @('cuffie', 'cuffia', 'cuffii', 'cuffio') },
        @{ Q = 'notebook 15'; F = @('notebook') }
    )
    foreach ($t in $targets) {
        $r = Get-Guide (Q 'guided' $t.Q)
        $top = @($r.i | Select-Object -First 3)
        Report ('B1_' + $t.Q.Replace(' ', '_')) ($r.s -eq 200 -and (Test-Heads $top $t.F)) ('primi 3 di "' + $t.Q + '": ' + (Short $top))
    }
    $r = Get-Guide (Q 'guided' 'notebook' '&ordinamento=p_basso')
    $top = @($r.i | Select-Object -First 3)
    Report 'B5_p_basso' ($r.s -eq 200 -and (Test-Heads $top @('notebook'))) ('"notebook" prima i meno costosi: ' + (Short $top))
    $r = Get-Guide (Q 'guided2' 'notebook')
    $top = @($r.i | Select-Object -First 3)
    Report 'B3_guided2' ($r.s -eq 200 -and (Test-Heads $top @('notebook'))) ('guided2 "notebook": ' + (Short $top))
    $r = Get-Guide ('mode=guided2&q=&st=' + $SectorId + '&limit=6')
    Report 'B6_guided2_senza_q' ($r.s -eq 200) ('guided2 st=' + $SectorId + ' senza q: HTTP ' + $r.s)
    $r = Get-Guide (Q 'guided' '??')
    Report 'B7_senza_parole' ($r.s -eq 200) ('guided "??": HTTP ' + $r.s + ', ' + @($r.i).Count + ' risultati')

    if ($Baseline -ne '') {
        $base = [IO.File]::ReadAllText($Baseline) | ConvertFrom-Json
        foreach ($c in $controls) {
            $old = @($base.('guided:' + $c).i); $r = Get-Guide (Q 'guided' $c); $new = @($r.i)
            $sameCat = ($new.Count -ge 3) -and -not (0..2 | Where-Object { $new[$_].c -ne $old[$_].c })
            $firstOk = ($new[0].id -eq $old[0].id) -or $new[0].t.Trim().ToLowerInvariant().StartsWith($c + ' ')
            Report ('B2_' + $c.Replace(' ', '_')) ($r.s -eq 200 -and $sameCat -and $firstOk) ('primo ' + $(if ($new[0].id -eq $old[0].id) { 'invariato' } else { 'cambiato in un titolo che inizia con "' + $c + '"' }) + ', categorie dei primi 3 invariate')
        }
        # B4 (header identico a prima) ritirato da HOME-TOP-SEARCH-2A: la ricerca in alto ha le sue chiavi, provate da Test-TopSearchHeadRanking.
    }
} finally { Stop-KsBrowser $b }
if ($fails.Count -gt 0) { Write-Host ('GUIDE_HEAD_NOUN_LAB FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'GUIDE_HEAD_NOUN_LAB PASS'
