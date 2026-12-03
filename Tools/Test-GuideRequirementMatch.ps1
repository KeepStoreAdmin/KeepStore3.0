[CmdletBinding()]
param(
    [switch]$Lab,
    [string]$LabBase = 'https://www.taikun.it:18843/',
    [string]$LabHost = 'www.taikun.it',
    [string]$Baseline = '',
    [switch]$CaptureBaseline
)

# HOME-AI-GUIDE-REQ-1A. La guida "Aiutami a scegliere" (search_suggest.aspx, mode=guided) incrocia la richiesta con Descrizione1 e
# Descrizione2: requisiti numero+unita con il loro contesto (RAM, disco, pollici), parole con cifre a confine ("i5"), parole
# "contiene"; chiave ReqScore in SQL prima del LIMIT dopo IdTier e HeadRank; prova per riga ("requirements") fino alla card.
# Senza parametri: unita del riconoscitore (App_Code/KeepStoreGuideRequirements.vb compilato qui), controlli sul sorgente, mutanti.
# Con -Lab: comportamento sul sito LAB; la verita viene dai titoli (regex di questo test), mai dal campo "requirements".
# -CaptureBaseline salva in -Baseline le risposte di oggi (header e controlli). Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fails = New-Object 'System.Collections.Generic.List[string]'
function Report([string]$Id, [bool]$Ok, [string]$Text) {
    if ($Ok) { Write-Host ('  ok   ' + $Id + ' ' + $Text) } else { Write-Host ('  FAIL ' + $Id + ' ' + $Text); $fails.Add($Id) }
}
$script:compiled = 0
function Get-Recognizer([string]$Code) {
    # Ogni compilazione ha un nome proprio: i mutanti si caricano nella stessa sessione.
    $script:compiled++
    $suffix = '_T' + $script:compiled
    $code2 = $Code.Replace('KeepStoreGuideRequirement', 'KeepStoreGuideRequirement' + $suffix)
    try { Add-Type -TypeDefinition $code2 -Language VisualBasic -ReferencedAssemblies 'System.dll', 'System.Core.dll' -ErrorAction Stop | Out-Null } catch { return $null }
    return ('KeepStoreGuideRequirement' + $suffix + 's') -as [type]
}
function Test-Hit($Type, [string]$Query, [string]$Text) {
    $reqs = $Type::Parse($Query)
    if ($reqs.Count -ne 1) { return $null }
    return [regex]::IsMatch($Text.ToLowerInvariant(), $reqs[0].Pattern)
}
function Find-UnitProblems($Type) {
    $p = New-Object 'System.Collections.Generic.List[string]'
    if ($null -eq $Type) { $p.Add('U0 il riconoscitore non compila o manca'); return , $p }
    $cases = @(
        @('U1', '8gb', 'ssd 128gb', $false), @('U1', '8gb', 'ddr4 8gb/ssd 256gb', $true),
        @('U2', '24', 'samsung odyssey 240hz 1ms', $false), @('U2', '24', 'monitor 24" led va', $true),
        @('U3', 'i5', 'intel core i5-1035g1 1.0ghz', $true), @('U3', 'i5', 'serie i50 plus', $false),
        @('U4', '16 gb ram', 'dimensione dischi: ssd 16gb', $false), @('U4', '16 gb ram', 'ram : 16 gb dimensione', $true),
        @('U4', '16 gb ram', 'full hd/ddr4 16gb/ssd 512gb', $true), @('U4', '16 gb ram', 'ddr3l 16gb / ssd', $true),
        @('U4', 'ram 8', 'ram:8 dimensione dischi:512', $true), @('U4', '8 gb ram', 'ram : 128 gb', $false),
        @('U5', '15,6 pollici', "display : 15,60 '' tecnologia", $true), @('U5', '15,6 pollici', 'notebook 15.6" led', $true),
        @('U5', '15,6 pollici', 'lunghezza 15,6 cm', $false),
        @('U6', '27 pollici', 'monitor 27" ips', $true), @('U6', '27 pollici', "pollici: 27 ''", $true),
        @('U6', '27"', "diagonale : 27 '' tecnologia", $true), @('U6', '27 pollici', 'display 27 pollici va', $true), @('U6', '27 pollici', 'tv 127" led', $false),
        @('U7', 'ssd 512', 'dimensione dischi:ssd 512gb', $true), @('U7', 'ssd 512', '512 gb ssd m.2', $true), @('U7', 'ssd 512', 'ram 512 mb', $false),
        @('U15', 'touch', 'grafica integrata : si touch screen : no', $false), @('U15', 'touch', '14" led fhd touchscreen / ddr4', $true),
        @('U15', 'touch', 'touch screen : no - display touch 10 punti', $true), @('U15', 'i7', 'core i7 : no', $false),
        @('U8', 'hdmi', '1xvga/2xhdmi', $true), @('U8', '144 hz', 'fhd @144hz ips', $true), @('U8', '144 hz', '1440hz', $false)
    )
    foreach ($c in $cases) {
        $hit = Test-Hit $Type $c[1] $c[2]
        if ($null -eq $hit) { $p.Add($c[0] + ' "' + $c[1] + '" non da un solo requisito'); continue }
        if ($hit -ne $c[3]) { $p.Add($c[0] + ' "' + $c[1] + '" su "' + $c[2] + '" atteso ' + $c[3]) }
    }
    $multi = @($Type::Parse('16gb notebook') | ForEach-Object { $_.Label })
    if ($multi.Count -ne 2 -or -not ($multi -contains 'notebook')) { $p.Add('U9 "16gb notebook": anche la prima parola e un requisito') }
    $many = $Type::Parse('notebook i7 16gb ram ssd 1tb 15,6 pollici windows 11 pro nero leggero')
    if ($many.Count -gt 6) { $p.Add('U10 piu di 6 requisiti') }
    $long = @($Type::Parse('notebook ' + ('x' * 60) + ' ' + ('9' * 40) + ' gb'))
    if (@($long | Where-Object { $_.Label.Length -gt 40 }).Count -gt 0 -or $long.Count -ne 1) { $p.Add('U17 parole o numeri lunghissimi: etichetta oltre 40 caratteri (il browser scarterebbe la risposta)') }
    $evil = $Type::Parse("a'; drop table x;-- ( ) \ %")
    if (@($evil | Where-Object { $_.Pattern -match "['\\%]" -or $_.Label -match "[;'\\%]" }).Count -gt 0) { $p.Add('U11 caratteri non ammessi nei pattern') }
    $r = $Type::Parse('notebook 16 gb ram')
    $e = @($Type::Evaluate($r, 'NOTEBOOK X', 'RAM : 16 gb Dimensione', 0))
    $e2 = @($Type::Evaluate($r, 'NOTEBOOK X', 'RAM : 16 gb Dimensione', 42))
    $e3 = @($Type::Evaluate($r, 'MOUSE', '', 0))
    $ok = $e.Count -eq 2 -and $e[0]['status'] -eq 'found' -and $e[0]['field'] -eq 'Descrizione1' -and $e[1]['status'] -eq 'found' -and $e[1]['field'] -eq 'Descrizione2' -and ([string]$e[1]['excerpt']).Contains('16 gb') -and ([string]$e[1]['excerpt']).Length -le 60
    if (-not $ok) { $p.Add('U12 prova: campo, stato o estratto errati') }
    if ($e2[1]['status'] -ne 'ambiguous') { $p.Add('U13 variante (TCId>0) con prova da Descrizione2 deve essere ambiguous') }
    if ($e3[0]['status'] -ne 'missing' -or $e3[0]['field'] -ne '' -or $e3[0]['excerpt'] -ne '') { $p.Add('U14 requisito mancante') }
    $e4 = @($Type::Evaluate($Type::Parse('touch'), 'X', 'Grafica Integrata : Si Touch screen : Si', 0))
    if ($e4[0]['status'] -ne 'found' -or -not ([string]$e4[0]['excerpt']).StartsWith('Integrata')) { $p.Add('U16 estratto non parte da inizio parola') }
    return , $p
}

function Get-Block([string]$Text, [string]$Header) {
    $m = [regex]::Match($Text, '(?s)' + [regex]::Escape($Header) + '.*?\r?\n    End Function')
    if ($m.Success) { return $m.Value } else { return '' }
}
function Find-SourceProblems([string]$Vb, [string]$Js, [string]$Page) {
    $p = New-Object 'System.Collections.Generic.List[string]'
    $sr = Get-Block $Vb 'Private Function BuildSearchResult('
    if ($sr -notmatch 'KeepStoreGuideRequirements\.Parse\(query\)' -or $sr -notmatch 'AS ReqScore' -or $sr -notmatch 'BuildOrderBy\(filters, guided, guided\)') { $p.Add('S1 guida v1: ReqScore non proiettato o non ordinato solo in guided') }
    if ($sr -notmatch 'KeepStoreGuideRequirements\.Evaluate\(') { $p.Add('S2 guida v1: prova per riga assente') }
    $order = Get-Block $Vb 'Private Function BuildOrderBy('
    if ($order -notmatch 'If requirementKey Then keys &= "ReqScore DESC, "' -or $order -notmatch '" ORDER BY IdTier DESC, HeadRank DESC, "') { $p.Add('S3 ReqScore non subito dopo IdTier e HeadRank') }
    $g2 = Get-Block $Vb 'Private Function BuildGuided2Result('
    if ($g2 -match 'ReqScore' -or $g2 -notmatch 'BuildOrderBy\(filters, True\)') { $p.Add('S4 guided2 non deve usare ReqScore') }
    if ($Vb -notmatch '\{"requirements", item\.Requirements\}' -and $Vb -notmatch 'output\("requirements"\) = item\.Requirements') { $p.Add('S5 JSON senza requirements') }
    if ($Js -notmatch 'requirements: requirementsOf\(row\.requirements\)' -or $Js -notmatch "keys\(r, \['label', 'status', 'field', 'excerpt'\]\)") { $p.Add('S6 validate non copia requirements con schema rigido') }
    if ($Js -notmatch 'Array\.isArray\(item\.requirements\)') { $p.Add('S7 evidence non usa la prova del server') }
    if ($Page -match 'ks-shopping-guide\.js"\) & "\?v=20261107-assistant-ux1e"') { $p.Add('S8 cache-buster di ks-shopping-guide.js non aggiornato') }
    return , $p
}

if (-not $Lab) {
    $reqPath = Join-Path $root 'App_Code\KeepStoreGuideRequirements.vb'
    $reqCode = if (Test-Path $reqPath) { [IO.File]::ReadAllText($reqPath) } else { '' }
    $type = if ($reqCode -ne '') { Get-Recognizer $reqCode } else { $null }
    $unit = Find-UnitProblems $type
    foreach ($x in $unit) { Report 'UNIT' $false $x }
    if ($unit.Count -eq 0) { Report 'UNIT' $true 'riconoscitore: contesto, confini sulle cifre, unita, pollici, limiti, prova' }
    $vb = [IO.File]::ReadAllText((Join-Path $root 'search_suggest.aspx.vb'))
    $js = [IO.File]::ReadAllText((Join-Path $root 'Public\assets\keepstore\js\ks-shopping-guide.js'))
    $page = [IO.File]::ReadAllText((Join-Path $root 'Default.aspx'))
    $src = Find-SourceProblems $vb $js $page
    foreach ($x in $src) { Report 'SRC' $false $x }
    if ($src.Count -eq 0) { Report 'SRC' $true 'sorgente: chiave solo in guided, prova per riga, validatore, card, cache-buster' }
    if ($unit.Count -eq 0 -and $src.Count -eq 0) {
        $unitMutants = @(
            @{ Id = 'MT2_CONFINE_CIFRE'; T = $reqCode.Replace('Private Const NumStart As String = "(^|[^0-9.,])"', 'Private Const NumStart As String = "()"') },
            @{ Id = 'MT3_CONTESTO_IGNORATO'; T = $reqCode.Replace('If ramContext Then', 'If False Then') },
            @{ Id = 'MT7_NEGAZIONE_IGNORATA'; T = $reqCode.Replace('Private Const NotNegated As String = "(?![^:;]{0,25}: ?(no|non|assente)([^a-z]|$))"', 'Private Const NotNegated As String = ""') }
        )
        foreach ($m in $unitMutants) {
            if ($m.T -eq $reqCode) { Report $m.Id $false 'mutante non applicato'; continue }
            Report $m.Id ((Find-UnitProblems (Get-Recognizer $m.T)).Count -gt 0) 'scoperto dalle prove di unita'
        }
        $srcMutants = @(
            @{ Id = 'MT1_CHIAVE_TOLTA'; V = $vb.Replace('If requirementKey Then keys &= "ReqScore DESC, "', 'If False Then keys &= ""'); J = $js },
            @{ Id = 'MT4_VALIDATE_SENZA_PROVA'; V = $vb; J = $js.Replace('requirements: requirementsOf(row.requirements)', 'requirements: null') },
            @{ Id = 'MT5_CHIAVE_DOPO_IL_PREZZO'; V = $vb.Replace('If requirementKey Then keys &= "ReqScore DESC, "', 'If False Then keys &= ""').Replace('Return keys & order.Substring(" ORDER BY ".Length)', 'Return keys & order.Substring(" ORDER BY ".Length) & If(requirementKey, ", ReqScore DESC", "")'); J = $js },
            @{ Id = 'MT6_CHIAVE_IN_GUIDED2'; V = $vb.Replace('BuildOrderBy(filters, True)', 'BuildOrderBy(filters, True, True)'); J = $js }
        )
        foreach ($m in $srcMutants) {
            if ($m.V -eq $vb -and $m.J -eq $js) { Report $m.Id $false 'mutante non applicato'; continue }
            Report $m.Id ((Find-SourceProblems $m.V $m.J $page).Count -gt 0) 'scoperto dal controllo del sorgente'
        }
    }
    if ($fails.Count -gt 0) { Write-Host ('GUIDE_REQUIREMENTS FAIL (' + $fails.Count + ')'); exit 1 }
    Write-Host 'GUIDE_REQUIREMENTS PASS'
    exit 0
}

. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$b = Start-KsBrowser -LoopbackHosts $LabHost -Width 1280 -Height 900
try {
    Open-KsUrl $b $LabBase
    function Get-Guide([string]$Query) {
        $url = $LabBase + 'search_suggest.aspx?' + $Query
        $js = '(async function(){var r=await fetch(' + (ConvertTo-Json $url -Compress) + ',{credentials:"same-origin",cache:"no-store"});var j={};try{j=await r.json();}catch(e){}return JSON.stringify({s:r.status,i:(j.suggestions||[]).map(function(x){return {id:String(x.id)+"/"+String(x.TCId),t:String(x.title||""),r:("requirements" in x)?(x.requirements||[]).length:-1};})});})()'
        return (Invoke-KsJs $b $js | ConvertFrom-Json)
    }
    function Q([string]$Text, [string]$Extra = '') { return 'mode=guided&q=' + [Uri]::EscapeDataString($Text) + '&limit=6' + $Extra }
    function Short([object[]]$Items) { return (($Items | ForEach-Object { $_.t.Substring(0, [Math]::Min(34, $_.t.Length)) }) -join ' | ') }
    function All-Match([object[]]$Items, [string[]]$Patterns) {
        foreach ($it in $Items) { $t = $it.t.ToLowerInvariant(); foreach ($pt in $Patterns) { if ($t -notmatch $pt) { return $false } } }
        return $true
    }
    $ram16 = '(ddr[0-9]?l? ?16 ?gb)|(16 ?gb ram)'
    $controls = @('notebook 16gb', 'monitor 27 pollici', 'stampante etichette', 'cuffie bluetooth', 'stampante laser')
    if ($CaptureBaseline) {
        $snap = @{}
        foreach ($c in $controls) { $snap['guided:' + $c] = Get-Guide (Q $c) }
        foreach ($h in @('notebook 16 gb ram', 'monitor 24 hdmi')) { $snap['header:' + $h] = Get-Guide ('q=' + [Uri]::EscapeDataString($h) + '&limit=8') }
        [IO.File]::WriteAllText($Baseline, ($snap | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false)))
        Write-Host ('baseline salvata in ' + $Baseline)
        return
    }
    # Precondizioni misurate sul LAB (SQL di sola lettura, 03/12/2026): notebook con titolo "NOTEBOOK ..." e RAM 16GB = 5;
    # monitor 24" (titolo 'MONITOR 24"') con HDMI = 5; notebook i5 con 8GB = 4.
    $r = Get-Guide (Q 'notebook 16 gb ram'); $top = @($r.i | Select-Object -First 5)
    Report 'B1_ram16' ($r.s -eq 200 -and $top.Count -eq 5 -and (All-Match $top @('^notebook ', $ram16))) ('"notebook 16 gb ram" primi 5: ' + (Short $top))
    $r = Get-Guide (Q 'monitor 24 hdmi'); $top = @($r.i | Select-Object -First 5)
    Report 'B2_monitor24' ($r.s -eq 200 -and $top.Count -eq 5 -and (All-Match $top @('^monitor 24"'))) ('"monitor 24 hdmi" primi 5: ' + (Short $top))
    $r = Get-Guide (Q 'notebook i5 8gb'); $top = @($r.i | Select-Object -First 4)
    Report 'B3_i5_8gb' ($r.s -eq 200 -and $top.Count -eq 4 -and (All-Match $top @('^notebook ', '(^|[^a-z0-9])i5([^0-9]|$)', '(^|[^0-9])8 ?gb'))) ('"notebook i5 8gb" primi 4: ' + (Short $top))
    $r = Get-Guide (Q 'notebook 16gb' '&ordinamento=p_basso'); $top = @($r.i | Select-Object -First 5)
    Report 'B5_p_basso' ($r.s -eq 200 -and $top.Count -eq 5 -and (All-Match $top @($ram16))) ('"notebook 16gb" prima i meno costosi: ' + (Short $top))
    $r = Get-Guide (Q '16gb notebook'); $top = @($r.i | Select-Object -First 5)
    Report 'B8_ordine_inverso' ($r.s -eq 200 -and $top.Count -eq 5 -and (All-Match $top @('^notebook ', $ram16))) ('"16gb notebook" primi 5: ' + (Short $top))
    $r = Get-Guide (Q 'notebook 16 gb ram')
    Report 'B6_prova_guided' (@($r.i | Where-Object { $_.r -lt 1 }).Count -eq 0) 'ogni risultato della guida porta i requisiti'
    $h = Get-Guide ('q=' + [Uri]::EscapeDataString('notebook 16 gb ram') + '&limit=8')
    Report 'B7_header_senza_prova' (@($h.i).Count -gt 0 -and @($h.i | Where-Object { $_.r -ne -1 }).Count -eq 0) 'la ricerca dell''header non porta requirements'
    $r = Get-Guide (Q '??')
    Report 'B9_senza_parole' ($r.s -eq 200) ('guided "??": HTTP ' + $r.s)

    if ($Baseline -ne '') {
        $base = [IO.File]::ReadAllText($Baseline) | ConvertFrom-Json
        foreach ($c in $controls) {
            $old = @($base.('guided:' + $c).i); $r = Get-Guide (Q $c); $new = @($r.i)
            $words = @($c.Split(' ') | Where-Object { $_ -ne 'pollici' })
            $allWords = $true; foreach ($w in $words) { if ($new.Count -eq 0 -or -not $new[0].t.ToLowerInvariant().Contains($w)) { $allWords = $false } }
            $same = ($new.Count -gt 0 -and $old.Count -gt 0 -and $new[0].id -eq $old[0].id)
            Report ('B4_' + $c.Replace(' ', '_')) ($r.s -eq 200 -and ($same -or $allWords)) ('primo ' + $(if ($same) { 'invariato' } else { 'cambiato in uno con tutti i termini nel titolo' }))
        }
        foreach ($hq in @('notebook 16 gb ram', 'monitor 24 hdmi')) {
            $old = @($base.('header:' + $hq).i | ForEach-Object { $_.id }) -join ','
            $new = @((Get-Guide ('q=' + [Uri]::EscapeDataString($hq) + '&limit=8')).i | ForEach-Object { $_.id }) -join ','
            Report ('B10_header_' + $hq.Replace(' ', '_')) ($old -eq $new -and $old -ne '') ('ricerca dell''header "' + $hq + '" identica a prima')
        }
    }
} finally { Stop-KsBrowser $b }
if ($fails.Count -gt 0) { Write-Host ('GUIDE_REQUIREMENTS_LAB FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'GUIDE_REQUIREMENTS_LAB PASS'
