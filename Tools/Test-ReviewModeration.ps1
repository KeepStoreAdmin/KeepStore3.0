[CmdletBinding()]
param([switch]$Lab, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# REVIEW-MODERATION-1A. Recensioni con 1 o 2 stelle in attesa di approvazione, dietro un interruttore spento di partenza.
# Colonna articoli_recensioni.Approvata: 0 = in attesa, 1 = pubblicata, 2 = nascosta (la scrive solo il gestionale).
# (A) contratto dei sorgenti, (B) classe vera compilata, (C) mutazioni; con -Lab (D) invii veri sul sito LAB con interruttore
# spento e acceso: riga scritta, messaggio, recensione in pagina. Il LAB torna com'era (file, web.config, righe). Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$helperRel = 'App_Code/KeepStoreReviewModeration.vb'
$setting = 'KeepStore.ReviewModeration.Enabled'
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (Test-Path -LiteralPath $p) { return [IO.File]::ReadAllText($p, $utf8) } else { return '' } }
function Get-Between([string]$text, [string]$from, [string]$to) {
    $i = $text.IndexOf($from); if ($i -lt 0) { return '' }
    $j = $text.IndexOf($to, $i + $from.Length); if ($j -lt 0) { return $text.Substring($i) }
    return $text.Substring($i, $j - $i)
}
$files = @{ aspx = Read-Repo 'articolo.aspx'; vb = Read-Repo 'articolo.aspx.vb'; helper = Read-Repo $helperRel; example = Read-Repo 'appSettings.config.example' }

function Test-Source([hashtable]$f, [switch]$Quiet) {
    $bad = New-Object Collections.Generic.List[string]
    $submit = Get-Between $f.vb 'Protected Sub btnReviewSubmit_Click' 'End Sub'
    $load = Get-Between $f.vb 'Private Function LoadProductReviews' 'End Function'
    if (([regex]::Matches($submit, 'KeepStoreReviewModeration\.IsEnabled\(\)')).Count -ne 1) { $bad.Add('A1 interruttore letto una volta sola per invio') }
    if ($submit -notmatch 'Dim status As Integer = KeepStoreReviewModeration\.StatusForNew\(KeepStoreReviewModeration\.IsEnabled\(\), rating\)' -or $submit -notmatch 'AddWithValue\("@approvata", status\)') { $bad.Add('A2 stato scritto dal modulo') }
    if ($submit -notmatch 'Session\("ks_review_flash"\) = KeepStoreReviewModeration\.ThanksText\(status\)') { $bad.Add('A3 messaggio dallo stesso valore dello stato') }
    if ($load -notmatch 'WHERE ArticoliId=@id AND Approvata=1 ') { $bad.Add('A4 in pagina solo le recensioni pubblicate') }
    if (([regex]::Matches($f.vb, 'INSERT INTO articoli_recensioni')).Count -ne 1) { $bad.Add('A5 un solo punto di scrittura') }
    if ($f.aspx -notmatch '<%: KeepStoreReviewModeration\.FormNote\(KeepStoreReviewModeration\.IsEnabled\(\)\) %>') { $bad.Add('A6 nota del modulo dal modulo') }
    if ($f.aspx -notmatch '<%: KeepStoreReviewModeration\.EmptyText\(KeepStoreReviewModeration\.IsEnabled\(\)\) %>') { $bad.Add('A6 stato vuoto dal modulo') }
    if ($f.aspx -match 'controlli anti-spam e pubblicata|Puoi essere il primo') { $bad.Add('A6 nota fissa nella pagina') }
    if ($f.example -notmatch ('<add key="' + [regex]::Escape($setting) + '" value="" />')) { $bad.Add('A7 interruttore spento nell''esempio') }
    if (-not $Quiet) { foreach ($x in $bad) { Write-Host ('  FAIL ' + $x) } }
    return ($bad.Count -eq 0)
}

$probe = @'
Imports System
Imports System.Collections.Generic
Public Module ModerationProbe
    Public Function Run() As String
        Dim r As New List(Of String)()
        r.Add("B01=" & (Not KeepStoreReviewModeration.IsEnabledText(Nothing) AndAlso Not KeepStoreReviewModeration.IsEnabledText("") AndAlso Not KeepStoreReviewModeration.IsEnabledText("  ")).ToString())
        r.Add("B02=" & (KeepStoreReviewModeration.IsEnabledText("true") AndAlso KeepStoreReviewModeration.IsEnabledText(" TRUE ")).ToString())
        r.Add("B03=" & (Not KeepStoreReviewModeration.IsEnabledText("false") AndAlso Not KeepStoreReviewModeration.IsEnabledText(" False ")).ToString())
        Dim typo As Boolean = True
        For Each s As String In New String() {"1", "si", "on", "yes", "tru", "0", "xyz"}
            If Not KeepStoreReviewModeration.IsEnabledText(s) Then typo = False
        Next
        r.Add("B04=" & typo.ToString())
        r.Add("B05=" & (Not KeepStoreReviewModeration.IsEnabled()).ToString())
        r.Add("B06=" & (KeepStoreReviewModeration.StatusForNew(True, 1) = 0 AndAlso KeepStoreReviewModeration.StatusForNew(True, 2) = 0 AndAlso KeepStoreReviewModeration.StatusForNew(True, 3) = 1 AndAlso KeepStoreReviewModeration.StatusForNew(True, 5) = 1 AndAlso KeepStoreReviewModeration.StatusForNew(False, 1) = 1).ToString())
        r.Add("B07=" & (KeepStoreReviewModeration.ThanksText(0).Contains("in attesa di approvazione") AndAlso Not KeepStoreReviewModeration.ThanksText(1).Contains("attesa")).ToString())
        r.Add("B08=" & (KeepStoreReviewModeration.FormNote(True).Contains("1 o 2 stelle vengono controllate") AndAlso KeepStoreReviewModeration.FormNote(False).Contains("pubblicata nella scheda prodotto")).ToString())
        r.Add("B09=" & (Not KeepStoreReviewModeration.EmptyText(True).Contains("primo") AndAlso KeepStoreReviewModeration.EmptyText(False).Contains("Puoi essere il primo")).ToString())
        Return String.Join(";", r.ToArray())
    End Function
End Module
'@
function Test-Behaviour([string]$moduleText, [switch]$Quiet) {
    if ($moduleText -eq '') { if (-not $Quiet) { Write-Host '  FAIL B classe assente' }; return $false }
    $p = New-Object CodeDom.Compiler.CompilerParameters
    $p.GenerateInMemory = $true
    foreach ($a in @('System.dll', 'System.Configuration.dll')) { [void]$p.ReferencedAssemblies.Add($a) }
    $c = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($moduleText, $probe))
    if ($c.Errors.HasErrors) { if (-not $Quiet) { foreach ($e in $c.Errors) { Write-Host ('  COMPILE ' + $e.ErrorText) } }; return $false }
    $out = [string]$c.CompiledAssembly.GetType('ModerationProbe').GetMethod('Run').Invoke($null, @())
    $ok = $true
    foreach ($kv in $out.Split(';')) { if (-not $kv.EndsWith('=True')) { $ok = $false; if (-not $Quiet) { Write-Host ('  FAIL ' + $kv) } } }
    return $ok
}

$okSource = Test-Source $files
$okBehaviour = Test-Behaviour $files.helper
if (-not ($okSource -and $okBehaviour)) { Write-Host 'REVIEW_MODERATION FAIL'; exit 1 }

$sourceMutants = @(
    @{ Id = 'M01_SEMPRE_PUBBLICATA'; File = 'vb'; Old = 'AddWithValue("@approvata", status)'; New = 'AddWithValue("@approvata", 1)' },
    @{ Id = 'M02_LETTURA_DIVERSO_DA_ZERO'; File = 'vb'; Old = 'AND Approvata=1 '; New = 'AND Approvata<>0 ' },
    @{ Id = 'M03_MESSAGGIO_FISSO'; File = 'vb'; Old = 'KeepStoreReviewModeration.ThanksText(status)'; New = '"Grazie, la recensione e stata salvata su KeepStore."' },
    @{ Id = 'M04_NOTA_FISSA'; File = 'aspx'; Old = '<%: KeepStoreReviewModeration.FormNote(KeepStoreReviewModeration.IsEnabled()) %>'; New = 'Recensione verificata con controlli anti-spam e pubblicata.' },
    @{ Id = 'M05_ACCESO_NELL_ESEMPIO'; File = 'example'; Old = ('<add key="' + $setting + '" value="" />'); New = ('<add key="' + $setting + '" value="true" />') }
)
$behaviourMutants = @(
    @{ Id = 'N01_SOLO_TRUE'; Old = 'Return value.Length > 0 AndAlso Not String.Equals(value, "false", StringComparison.OrdinalIgnoreCase)'; New = 'Return String.Equals(value, "true", StringComparison.OrdinalIgnoreCase)' },
    @{ Id = 'N02_ASSENTE_ACCESO'; Old = 'value.Length > 0 AndAlso '; New = '' },
    @{ Id = 'N03_TUTTE_IN_ATTESA'; Old = 'enabled AndAlso rating <= LowRatingMax'; New = 'enabled' },
    @{ Id = 'N04_SOLO_UNA_STELLA'; Old = 'LowRatingMax As Integer = 2'; New = 'LowRatingMax As Integer = 1' },
    @{ Id = 'N05_IGNORA_INTERRUTTORE'; Old = 'enabled AndAlso rating <= LowRatingMax'; New = 'rating <= LowRatingMax' }
)
$bad = 0
foreach ($mu in $sourceMutants) {
    $copy = @{}; foreach ($k in $files.Keys) { $copy[$k] = $files[$k] }
    if (-not $copy[$mu.File].Contains($mu.Old)) { Write-Host ('  MUTANT_NOT_APPLICABLE ' + $mu.Id); $bad++; continue }
    $copy[$mu.File] = $copy[$mu.File].Replace($mu.Old, $mu.New)
    if (Test-Source $copy -Quiet) { Write-Host ('  MUTANT_SURVIVED ' + $mu.Id); $bad++ }
}
foreach ($mu in $behaviourMutants) {
    if (-not $files.helper.Contains($mu.Old)) { Write-Host ('  MUTANT_NOT_APPLICABLE ' + $mu.Id); $bad++; continue }
    if (Test-Behaviour ($files.helper.Replace($mu.Old, $mu.New)) -Quiet) { Write-Host ('  MUTANT_SURVIVED ' + $mu.Id); $bad++ }
}
if ($bad -gt 0) { Write-Host 'REVIEW_MODERATION FAIL (mutanti)'; exit 1 }
Write-Host ('REVIEW_MODERATION SOURCE PASS (' + ($sourceMutants.Count + $behaviourMutants.Count) + ' mutanti)')
if (-not $Lab) { exit 0 }

# (D) sito LAB: articolo senza recensioni, testi con un marcatore unico, righe tolte alla fine per id.
$siteFiles = @('articolo.aspx', 'articolo.aspx.vb', $helperRel, 'appSettings.config.example')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$webConfig = Join-Path $SitePath 'web.config'
if ([IO.File]::ReadAllText($webConfig).Contains($setting)) { Write-Host 'REVIEW_MODERATION FAIL: il web.config del LAB ha gia la chiave della prova (prova interrotta)'; Close-LabSite; exit 1 }
$product = 17189
$mark = 'ksrev' + [Guid]::NewGuid().ToString('N').Substring(0, 10)
$path = '/articolo.aspx?id=' + $product
function Get-Nav([string]$html) { return ([Net.WebUtility]::HtmlDecode($html) -replace '\s+', ' ') }
# Un invio vero da un visitatore nuovo; torna lo stato scritto, la pagina dopo l'invio e quella vista da un altro visitatore.
function Send-Review([string]$tag, [int]$rating) {
    $jar = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt')
    $page = Invoke-Http $path $jar
    if ($page.Status -eq 301 -or $page.Status -eq 302) { $script:path = $page.Location -replace '^https?://[^/]+', ''; $page = Invoke-Http $script:path $jar }
    $set = @{ '__EVENTTARGET' = (Get-PostTarget $page.Body 'btnReviewSubmit'); '__EVENTARGUMENT' = '' }
    $rate = [regex]::Match($page.Body, '<select[^>]*name="([^"]*ddlReviewRating)"').Groups[1].Value
    if ($page.Status -ne 200 -or $set['__EVENTTARGET'] -eq '' -or $rate -eq '') { throw ('PAGINA_SENZA_MODULO ' + $page.Status) }
    $set[$rate] = [string]$rating
    $set[(Get-FieldName $page.Body 'txtReviewName')] = 'Prova KeepStore'
    $set[(Get-FieldName $page.Body 'txtReviewEmail')] = $tag + '@example.invalid'
    $set[(Get-FieldName $page.Body 'txtReviewTitle')] = 'Prova ' + $tag
    $text = [regex]::Match($page.Body, '<textarea[^>]*name="([^"]*txtReviewText)"').Groups[1].Value
    $set[$text] = 'Commento di prova del test automatico, codice ' + $tag + '.'
    $f = New-FullFormFile $page.Body $set
    $post = Invoke-Http $script:path $jar $f $script:path
    $after = Invoke-Http $script:path $jar
    $other = Invoke-Http $script:path (Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt'))
    $status = Get-Scalar ("SELECT Approvata AS ksval FROM articoli_recensioni WHERE Email='" + $tag + "@example.invalid';")
    return [pscustomobject]@{ Post = $post.Status; Status = $status; After = (Get-Nav $after.Body); Other = (Get-Nav $other.Body); OtherCode = $other.Status }
}
$held = 'in attesa di approvazione'
$before = Get-Scalar 'SELECT COUNT(*) AS ksval FROM articoli_recensioni;'
$original = @{}; foreach ($f in ($siteFiles + @('web.config'))) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
try {
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), [IO.File]::ReadAllBytes((Join-Path $root $f))) }
    # spento (chiave assente): una stella esce subito e i testi sono quelli di prima
    $empty = Get-Nav (Invoke-Http $path (Join-Path $tmp 'jar0.txt')).Body
    Check ($empty.Contains('Puoi essere il primo') -and $empty.Contains('controlli anti-spam e pubblicata')) 'D1 spento: testi di prima'
    $t = $mark + 'a'; $r = Send-Review $t 1
    Check ($r.Post -eq 302 -and $r.Status -eq '1' -and $r.After.Contains('stata salvata su KeepStore') -and $r.OtherCode -eq 200 -and $r.Other.Contains($t)) ('D2 spento: 1 stella pubblicata subito (' + $r.Post + ', stato ' + $r.Status + ')')

    # acceso con un valore scritto a modo suo (si): trattiene lo stesso
    $wc = [IO.File]::ReadAllText($webConfig, $utf8); $anchor = "`n  <appSettings>`r`n"
    if (([regex]::Matches($wc, $anchor)).Count -ne 1) { throw 'WEB_CONFIG_SENZA_APPSETTINGS' }
    [IO.File]::WriteAllText($webConfig, $wc.Replace($anchor, $anchor + "    <add key=`"$setting`" value=`"si`" />`r`n"), $utf8)
    foreach ($case in @(@('b', 1, '0'), @('c', 2, '0'), @('d', 3, '1'), @('e', 5, '1'))) {
        $t = $mark + $case[0]; $r = Send-Review $t $case[1]
        $wait = $case[2] -eq '0'
        # la recensione di controllo (a) deve vedersi: senza, l'assenza potrebbe essere un errore di lettura
        $ok = $r.Post -eq 302 -and $r.Status -eq $case[2] -and $r.After.Contains($held) -eq $wait -and $r.OtherCode -eq 200 -and $r.Other.Contains($mark + 'a') -and $r.Other.Contains($t) -eq (-not $wait)
        Check $ok ('D3 acceso: ' + $case[1] + ' stelle, stato ' + $r.Status + $(if ($wait) { ', in attesa e non in pagina' } else { ', in pagina' }))
        if ($case[0] -eq 'b') { Check ($r.After.Contains('Le recensioni con 1 o 2 stelle vengono controllate da noi') -and -not $r.After.Contains('anti-spam e pubblicata')) 'D4 acceso: la pagina dichiara il controllo' }
    }
    # approvata dal gestionale: esce; nascosta: sparisce e non pesa sul conteggio
    $null = Invoke-Sql ("UPDATE articoli_recensioni SET Approvata=1 WHERE Email='" + $mark + "b@example.invalid'; UPDATE articoli_recensioni SET Approvata=2 WHERE Email='" + $mark + "e@example.invalid';") -Write
    $h = Get-Nav (Invoke-Http $path (Join-Path $tmp 'jar9.txt')).Body
    Check ($h.Contains($mark + 'a') -and $h.Contains($mark + 'b') -and -not $h.Contains($mark + 'c') -and $h.Contains($mark + 'd') -and -not $h.Contains($mark + 'e') -and $h.Contains('1,7 su 5 - 3 recensioni')) 'D5 approvata in pagina, nascosta e in attesa fuori da elenco, media e conteggio'
} finally {
    foreach ($f in $original.Keys) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    $null = Invoke-Sql ("DELETE FROM articoli_recensioni WHERE Email LIKE '" + $mark + "_@example.invalid'; ALTER TABLE articoli_recensioni AUTO_INCREMENT=1;") -Write
    Check ((Get-Scalar 'SELECT COUNT(*) AS ksval FROM articoli_recensioni;') -eq $before) 'D9 righe della prova tolte'
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host 'REVIEW_MODERATION FAIL (LAB)'; exit 1 }
Write-Host 'REVIEW_MODERATION PASS'
exit 0
