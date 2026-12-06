[CmdletBinding()]
param(
    # Prova sul sito del LAB con una scrittura di prova su una riga di articoli_giacenze, ripristinata alla fine.
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    [int]$ArticleId = 18503,
    [int]$ControlArticleId = 20063
)

# COMPARE-HOME-FRACTION-BUY-1A - HOME ("In arrivo") e pagina del confronto senza pulsante del carrello quando la
# quantita netta (giacenza meno impegnata, lo stesso calcolo del carrello) e sotto 1 pezzo, anche se frazionaria (06/12/2026).
# Il carrello aggiunge 1 pezzo e rifiuta con netto < 1: prima HOME e confronto usavano netto > 0.
# Parte sorgente con mutazioni (sempre); parte -Lab: netto 0,5 -> nessun pulsante, netto 1,5 -> pulsante. Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    if (-not $text.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($old, $new)
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}

$files = @{ home = 'Default.aspx.vb'; compare = 'App_Code\CompareCommercialSnapshotProvider.vb' }
$src = @{}
foreach ($k in $files.Keys) { $src[$k] = Read-Repo $files[$k] }

function Test-Home([string]$vb) {
    $take = Get-Block $vb 'Private Function TakeHomeArrivalsRows(' 'End Function'
    $flag = Get-Block $take 'selected("HomeInformativeOnly") =' "`n"
    $next = $take.Substring([Math]::Min($take.Length, $take.IndexOf($flag) + $flag.Length))
    $rule = $flag + $next.Substring(0, [Math]::Max(0, $next.IndexOf("`n") + 1))
    $flat = [regex]::Replace($rule, '\s+', ' ')
    return ($flat -match '\(group = 1 AndAlso \(ToDecimal\(row\("Giacenza"\)\) <= 0D OrElse AvailabilityDisplayHelper\.BuildFromDataItem\(row, HttpContext\.Current\)\.AvailableQty < 1D\)\)' -and
        -not $flat.Contains('IsAvailable'))
}
function Test-Compare([string]$vb) {
    $flat = [regex]::Replace($vb, '\s+', ' ')
    return ($flat -match 'Return New CompareCommercialSnapshotItem\(key, CompareCommercialFailure\.None, price, availability\.AvailableQty >= 1D, availability\.Text\)' -and
        -not $flat.Contains('availability.IsAvailable, availability.Text'))
}

Check (Test-Home $src.home) 'S01 HOME: In arrivo informativo con netto sotto 1 pezzo'
Check (Test-Compare $src.compare) 'S02 confronto: acquistabile solo con netto di almeno 1 pezzo'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Home (Mutate $src.home '.AvailableQty < 1D)' '.AvailableQty <= 0D)' 'M01')) 'M01 HOME soglia netto > 0'
    Detected (Test-Home (Mutate $src.home 'HttpContext.Current).AvailableQty < 1D)' 'HttpContext.Current).IsAvailable = False)' 'M02')) 'M02 HOME torna a IsAvailable'
    Detected (Test-Home (Mutate $src.home '(group = 1 AndAlso' '(group = 1 OrElse' 'M03')) 'M03 HOME anche le Novita informative'
    Detected (Test-Compare (Mutate $src.compare 'availability.AvailableQty >= 1D, availability.Text)' 'availability.IsAvailable, availability.Text)' 'M04')) 'M04 confronto torna a IsAvailable'
    Detected (Test-Compare (Mutate $src.compare 'availability.AvailableQty >= 1D, availability.Text)' 'availability.AvailableQty > 0D, availability.Text)' 'M05')) 'M05 confronto soglia netto > 0'
    Detected (Test-Home (Mutate $src.home '(ToDecimal(row("Giacenza")) <= 0D OrElse AvailabilityDisplayHelper' '(AvailabilityDisplayHelper' 'M06')) 'M06 HOME senza la guardia Giacenza <= 0 (aggiungerebbe pulsanti)'
}

if ($Lab) {
    $before = $failures.Count
    foreach ($k in $files.Keys) {
        $path = Join-Path $LabSite $files[$k]
        $labText = if (Test-Path -LiteralPath $path) { [IO.File]::ReadAllText($path) -replace "`r`n", "`n" } else { '' }
        Check ($labText -eq $src[$k]) ('L00 LAB ' + $files[$k] + ' uguale al repository')
    }
    if ($failures.Count -gt $before) { throw ('LAB_NOT_SYNCED: ' + (($failures | Select-Object -Skip $before) -join '; ')) }

    $sqlTool = Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1'
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-fraction-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $where = 'MagazziniId=1 AND ArticoliId=' + $ArticleId + ' AND TCId=-1'
    function Invoke-LabSql([string]$sql, [switch]$Write) {
        $file = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
        [IO.File]::WriteAllText($file, $sql, (New-Object Text.UTF8Encoding($false)))
        $out = if ($Write) { & powershell -NoProfile -ExecutionPolicy RemoteSigned -File $sqlTool -SqlFile $file -Write } else { & powershell -NoProfile -ExecutionPolicy RemoteSigned -File $sqlTool -SqlFile $file }
        Remove-Item -LiteralPath $file -Force
        if (-not (($out | Select-Object -First 1) -match 'exit=0')) { throw ('LAB_SQL_FAILED: ' + ($out -join ' | ')) }
        return @($out | Select-Object -Skip 1)
    }
    function Get-Row {
        $rows = Invoke-LabSql ('SELECT COUNT(*) AS n, MAX(Giacenza) AS g, MAX(Impegnata) AS i, MAX(Disponibilita) AS d, MAX(InOrdine) AS o, COUNT(*) AS t FROM articoli_giacenze WHERE ' + $where + '; SELECT CONCAT(@@server_uuid, ''|'', (SELECT COUNT(*) FROM information_schema.triggers WHERE trigger_schema=DATABASE() AND event_object_table=''articoli_giacenze''), ''|'', (SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name=''articoli_giacenze'' AND LOWER(EXTRA) LIKE ''%on update%'')) AS guard;')
        return (($rows[1] -split "`t") + @($rows[3]))
    }
    $orig = Get-Row
    if ($orig[0] -ne '1') { throw ('LAB_ROW_NOT_UNIQUE ' + $orig[0]) }
    # Nessun trigger sulla tabella: la scrittura di prova tocca solo Giacenza e Impegnata, si ripristina e si verifica la riga intera.
    if ($orig[6] -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10|0|0') { throw ('LAB_GUARD_FAILED (uuid|trigger|on update) ' + $orig[6]) }
    $origG = $orig[1]; $origI = $orig[2]

    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Open-Page($b, [string]$path) {
        $null = Invoke-KsCdp $b 'Page.bringToFront'
        Open-KsUrl $b ($BaseUrl + $path) | Out-Null; Start-Sleep -Milliseconds 2500
    }
    # Scheda HOME dell'articolo: etichetta, pulsante del carrello, testo della disponibilita. Le schede "In arrivo"
    # cambiano a ogni caricamento: si ricarica finche l'articolo compare (al massimo 15 volte).
    function Home-Card($b) {
        $js = "(function(){var c=[].slice.call(document.querySelectorAll('.card-product')).filter(function(c){var a=c.querySelector('a.ks-card-title');return a&&/[?&]id=" + $ArticleId + "(&|$)/.test(a.getAttribute('href')||'')});" +
            "return JSON.stringify({n:c.length,arrivo:c.filter(function(x){return ((x.querySelector('.ks-card-tag')||{}).textContent||'')==='In arrivo'}).length,buy:c.filter(function(x){return !!x.querySelector('.js-ks-cart-link')}).length,action:c.filter(function(x){return !!x.querySelector('[name=ksCartAction]')}).length,text:c.length?c[0].textContent.replace(/\s+/g,' ').trim().slice(0,300):''})})()"
        for ($try = 1; $try -le 15; $try++) {
            Open-Page $b ''
            $card = ([string](Invoke-KsJs $b $js)) | ConvertFrom-Json
            if ($card.n -gt 0) { return $card }
        }
        return $card
    }
    # Pagina del confronto con l'articolo e un articolo di controllo disponibile (netto intero >= 1).
    function Compare-Cards($b) {
        Open-Page $b ''
        $null = Invoke-KsJs $b ("(function(){localStorage.setItem('ks_compare_products',JSON.stringify([{id:'" + $ArticleId + "',tcid:'-1',title:'A'},{id:'" + $ControlArticleId + "',tcid:'-1',title:'B'}]));return 1})()")
        Open-Page $b 'compare.aspx'
        Start-Sleep -Milliseconds 2500
        $js = "(function(){var r={};[].slice.call(document.querySelectorAll('.ks-compare-page-card')).forEach(function(c){var b=c.querySelector('.js-ks-cart-link');var id=b?b.getAttribute('data-ks-id'):'';var t=c.textContent.replace(/\s+/g,' ').trim();r[c.querySelector('.link').textContent.trim()]={buy:!!b,id:id,text:t.slice(0,300)}});return JSON.stringify(r)})()"
        return ([string](Invoke-KsJs $b $js)) | ConvertFrom-Json
    }

    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
        foreach ($case in @(@{ g = '1'; i = '0.5'; net = '0,5'; buy = $false }, @{ g = '1'; i = '0.00001'; net = '0,99999'; buy = $false }, @{ g = '1'; i = '0'; net = '1'; buy = $true })) {
            $null = Invoke-LabSql ('UPDATE articoli_giacenze SET Giacenza=' + $case.g + ', Impegnata=' + $case.i + ' WHERE ' + $where + ';') -Write
            $now = Get-Row
            Check ([decimal]::Parse($now[1], [Globalization.CultureInfo]::InvariantCulture) - [decimal]::Parse($now[2], [Globalization.CultureInfo]::InvariantCulture) -eq [decimal]::Parse($case.net.Replace(',', '.'), [Globalization.CultureInfo]::InvariantCulture)) ('L01 netto ' + $case.net + ' scritto (' + ($now -join ',') + ')')
            $h = Home-Card $b
            if ($case.buy) {
                # Con netto 1 l'articolo puo finire anche in un'altra fascia: basta una sua scheda con il pulsante.
                Check ($h.n -ge 1 -and $h.buy -ge 1 -and $h.action -ge 1) ('L02 netto ' + $case.net + ' HOME: scheda con il pulsante del carrello (' + ($h | ConvertTo-Json -Compress) + ')')
            } else {
                Check ($h.arrivo -ge 1 -and $h.buy -eq 0 -and $h.action -eq 0) ('L02 netto ' + $case.net + ' HOME: scheda In arrivo senza pulsanti, nessuna altra scheda acquistabile (' + ($h | ConvertTo-Json -Compress) + ')')
            }
            $c = Compare-Cards $b
            $a = $c.PSObject.Properties | Where-Object { $_.Name -eq 'A' } | Select-Object -First 1
            $ctl = $c.PSObject.Properties | Where-Object { $_.Name -eq 'B' } | Select-Object -First 1
            Check ($null -ne $a -and $a.Value.buy -eq $case.buy -and $a.Value.text -notmatch 'Dati non verificabili|Verifica in corso') ('L04 netto ' + $case.net + ' confronto: Aggiungi ' + $(if ($case.buy) { 'presente' } else { 'assente' }) + ' con dati verificati (' + ($c | ConvertTo-Json -Compress -Depth 4) + ')')
            Check ($null -ne $ctl -and $ctl.Value.buy -and $ctl.Value.id -eq [string]$ControlArticleId) ('L05 netto ' + $case.net + ' confronto: articolo di controllo con Aggiungi (' + ($c | ConvertTo-Json -Compress -Depth 4) + ')')
        }
    } finally {
        # Prima il ripristino della riga, poi la pulizia del browser (un errore del browser non salta il ripristino).
        $null = Invoke-LabSql ('UPDATE articoli_giacenze SET Giacenza=' + $origG + ', Impegnata=' + $origI + ' WHERE ' + $where + ';') -Write
        $back = Get-Row
        try { $null = Invoke-KsJs $b "(function(){localStorage.removeItem('ks_compare_products');return 1})()" } catch { }
        try { Stop-KsBrowser $b } catch { }
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        if (($back -join ',') -ne ($orig -join ',')) { throw ('LAB_RESTORE_FAILED ' + ($back -join ',') + ' atteso ' + ($orig -join ',')) }
    }
    Check (($back -join ',') -eq ($orig -join ',')) ('L06 riga ripristinata identica (' + ($orig -join ',') + ')')
}

if ($failures.Count -gt 0) {
    Write-Output ('COMPARE_HOME_FRACTION_BUY_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('COMPARE_HOME_FRACTION_BUY_PASS checks=' + $passes)
