[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB con banner di prova temporanei dell'azienda 1 nel database del LAB (cancellati alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/'
)

# HOME-BANNER-TARGET-1A - il banner in alto della HOME fa quello che dice il gestionale (decisione PO 08/12/2026).
# frmBannerV2 (gestionale) scrive bannerv2.Target: "No Link" = _self (banner non cliccabile, nessun pulsante), "Link Interno" = _parent
# (stessa scheda, come oggi), "Link Esterno" = _blank (nuova scheda, rel noopener; un dominio esterno solo con http/https e ://).
# Prima (stable 29495e7c): Target mai letto, link normalizzato due volte, e java&#9;script: o http:host uscivano invariati (XSS e redirect).
# Ora: StorefrontBannerLinkPolicy (classe pura) decide modo, controllo finale dei link del sito, link esterno e tag; il link si calcola
# una volta nei produttori di Default.aspx.vb. Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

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
function Get-Between([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}
function Count-Of([string]$text, [string]$what) { return ([regex]::Matches($text, [regex]::Escape($what))).Count }

$vbSrc = Read-Repo 'Default.aspx.vb'
$aspxSrc = Read-Repo 'Default.aspx'
$policySrc = Read-Repo 'App_Code/StorefrontBannerLinkPolicy.vb'

# 1. Sorgente della pagina.
$mediaOpen = '<%# BannerMediaOpenTag(Eval("LinkMode"), Eval("LinkUrl"), Eval("Caption"), "ks-home-hero-media") %>'
$mediaClose = '<%# BannerMediaCloseTag(Eval("LinkMode")) %>'
$ctaGate = "<asp:PlaceHolder runat=""server"" Visible='<%# BannerHasLink(Eval(""LinkMode"")) %>'>"
$ctaLink = "<a href='<%# SafeText(Eval(""LinkUrl"")) %>' class=""tf-btn btn-large animate-btn bg-primary text-white""<%# BannerTargetAttributes(Eval(""LinkMode"")) %>>"
function Get-SourceFailures([string]$vb, [string]$aspx) {
    $f = New-Object System.Collections.Generic.List[string]
    $hero = Get-Between $aspx '<asp:Repeater ID="rptHeroSlides"' '</asp:Repeater>'
    if ($hero -eq '') { $f.Add('S00 ripetitore dei banner assente'); return $f.ToArray() }
    if ($hero.Contains('ResolveLink(') -or $hero.Contains('HomeHeroCtaText(')) { $f.Add('S01 link normalizzato di nuovo nel markup') }
    if ((Count-Of $hero $mediaOpen) -ne 1 -or (Count-Of $hero $mediaClose) -ne 1 -or $hero.IndexOf($mediaOpen) -gt $hero.IndexOf('<img ') -or $hero.IndexOf($mediaClose) -lt $hero.IndexOf('<img ')) { $f.Add('S02 immagine senza il tag dal modo del link') }
    $actions = Get-Between $hero $ctaGate '</asp:PlaceHolder>'
    if ($actions -eq '' -or -not $actions.Contains('<div class="ks-home-hero-actions') -or -not $actions.Contains($ctaLink) -or
        -not $actions.Contains('<span><%# SafeText(Eval("CtaText")) %></span><%# BannerNewTabHint(Eval("LinkMode")) %>')) { $f.Add('S03 pulsante non legato al modo del link') }
    if ((Count-Of $hero '<a ') -ne 1) { $f.Add('S04 un solo collegamento scritto nel markup (il pulsante)') }
    $fallback = Get-Between $vb 'Private Function HeroSlidesFallback() As DataTable' 'End Function'
    if (-not $fallback.Contains('dt.Columns.Add("LinkMode", GetType(String))') -or -not $fallback.Contains('dt.Columns.Add("CtaText", GetType(String))')) { $f.Add('S05 colonne LinkMode e CtaText assenti') }
    $wide = Get-Between $vb 'Private Function GetHeroWideBanners() As DataTable' 'End Function'
    if (-not $wide.Contains('Link AS LinkUrl, Target ')) { $f.Add('S06 Target non letto da bannerv2') }
    $prep = Get-Between $vb 'Private Function PrepareHeroRows(' 'End Function'
    if (-not $prep.Contains('StorefrontBannerLinkPolicy.ResolveMode(If(row.Table.Columns.Contains("Target"), Convert.ToString(row("Target")), Nothing), rawLink)') -or
        -not $prep.Contains('SetBannerLink(newRow, rawLink, linkMode)')) { $f.Add('S07 modo non calcolato nel produttore') }
    $side = Get-Between $vb 'Private Function ConvertSideRowsToHeroRows(' 'End Function'
    if (-not $side.Contains('SetBannerLink(newRow, Convert.ToString(If(row.Table.Columns.Contains("LinkUrl"), row("LinkUrl"), String.Empty)), StorefrontBannerLinkPolicy.ModeInternal)')) { $f.Add('S08 slide promossa senza modo interno') }
    $set = Get-Between $vb 'Private Sub SetBannerLink(' 'End Sub'
    if (-not $set.Contains('StorefrontBannerLinkPolicy.TryExternal(HttpUtility.HtmlDecode(Convert.ToString(rawLink)).Trim(), absoluteLink, host) AndAlso Not IsOwnStorefrontHost(host)') -or
        -not $set.Contains('row("CtaText") = If(isExternalUrl, "Scopri di pi') -or -not $set.Contains('row("LinkUrl") = link')) { $f.Add('S09 link esterno o testo del pulsante') }
    $norm = Get-Between $vb 'Private Function NormalizeProjectLink(' 'End Function'
    if ((Count-Of $norm 'Return SafeProjectLink(') -ne 3 -or $norm -match '\n\s*Return link\s*\n') { $f.Add('S10 controllo finale mancante su un risultato del normalizzatore') }
    if (-not $vb.Contains('Return If(StorefrontBannerLinkPolicy.IsSafeLink(link), link, defaultLink)')) { $f.Add('S11 SafeProjectLink senza IsSafeLink') }
    return $f.ToArray()
}
$srcFail = @(Get-SourceFailures $vbSrc $aspxSrc)
Check ($srcFail.Count -eq 0) ('S01-S11 sorgente: ' + ($srcFail -join '; '))
if ($srcFail.Count -eq 0) {
    $mutants = @(
        @('M1 ResolveLink di nuovo sull''immagine', $vbSrc, (Mutate $aspxSrc $mediaOpen "<a href='<%# SafeText(ResolveLink(Eval(""LinkUrl""), ""articoli.aspx"")) %>' class=""ks-home-hero-media"">" 'M1')),
        @('M2 pulsante anche senza link', $vbSrc, (Mutate $aspxSrc $ctaGate '<asp:PlaceHolder runat="server">' 'M2')),
        @('M3 Target non letto', (Mutate $vbSrc 'Link AS LinkUrl, Target ' 'Link AS LinkUrl ' 'M3'), $aspxSrc),
        @('M4 un risultato senza controllo finale', (Mutate $vbSrc 'Return SafeProjectLink(link, defaultLink)' 'Return link' 'M4'), $aspxSrc),
        @('M5 esterno anche verso il proprio dominio', (Mutate $vbSrc ' AndAlso Not IsOwnStorefrontHost(host)' '' 'M5'), $aspxSrc)
    )
    foreach ($m in $mutants) { Check (@(Get-SourceFailures $m[1] $m[2]).Count -gt 0) ('MUT_' + $m[0] + ' mutazione sorgente non rilevata') }
}

# 2. Comportamento della classe reale (collaudo VB) piu mutazioni comportamentali.
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('ks-banner-' + [guid]::NewGuid().ToString('N'))
function Invoke-Harness([string]$policyPath, [string]$name) {
    $exe = Join-Path $tempRoot ($name + '.exe')
    & $compiler /nologo /target:exe "/out:$exe" /reference:System.dll /reference:System.Web.dll $policyPath (Join-Path $repoRoot 'Tools\StorefrontBannerLinkPolicyHarness.vb') | Out-Null
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ ExitCode = 99; Output = @('COMPILE_FAILED') } }
    $lines = @(& $exe)
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $lines }
}
New-Item -ItemType Directory -Path $tempRoot | Out-Null
try {
    $real = Invoke-Harness (Join-Path $repoRoot 'App_Code\StorefrontBannerLinkPolicy.vb') 'real'
    Check ($real.ExitCode -eq 0) ('H01 collaudo sulla classe reale: ' + ((@($real.Output) | Where-Object { $_ -like 'FAIL *' -or $_ -eq 'COMPILE_FAILED' }) -join '; '))
    if ($real.ExitCode -eq 0) {
        $behaviour = @(
            @('B1 senza controllo dei caratteri di controllo', 'If code < &H20 OrElse code = &H7F Then Return True', 'If code < 0 Then Return True'),
            @('B2 senza controllo dei due punti', 'If colon < 0 Then Return True', 'If colon >= -1 Then Return True'),
            # Il :// esplicito non ha un mutante osservabile: Uri di .NET 4.x rifiuta gia http:host e http:/host (misura del 08/12/2026).
            @('B3 barra rovesciata accettata', ' OrElse link.IndexOf("\"c) >= 0 Then Return False', ' Then Return False'),
            @('B4 _self ignorato', 'If String.Equals(target, "_self", StringComparison.OrdinalIgnoreCase) Then Return ModeNone', 'If String.Equals(target, "_none", StringComparison.OrdinalIgnoreCase) Then Return ModeNone'),
            @('B5 _blank con le maiuscole', 'If String.Equals(target, "_blank", StringComparison.OrdinalIgnoreCase)', 'If String.Equals(target, "_blank", StringComparison.Ordinal)'),
            @('B6 credenziali accettate', 'If parsed.UserInfo.Length > 0 OrElse', 'If False OrElse')
        )
        foreach ($b in $behaviour) {
            $path = Join-Path $tempRoot ('mut' + $b[0].Substring(1, 1) + '.vb')
            [IO.File]::WriteAllText($path, (Mutate $policySrc $b[1] $b[2] $b[0]))
            Check ((Invoke-Harness $path ('mut' + $b[0].Substring(1, 1))).ExitCode -ne 0) ('MUT_' + $b[0] + ' mutazione comportamentale non rilevata')
        }
    }
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        $resolvedTemp = (Resolve-Path -LiteralPath $tempRoot).Path
        if (-not $resolvedTemp.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) { throw 'UNSAFE_TEMP_CLEANUP_PATH' }
        Remove-Item -LiteralPath $resolvedTemp -Recurse -Force
    }
}

# 3. LAB: banner di prova dell'azienda 1 (immagini distinte presenti nel sito del LAB), HTML della HOME da ospite.
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    $tmp = Join-Path $env:TEMP ('ks-bannertarget-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    function Invoke-Lab([string]$sql, [switch]$Write) {
        $f = Join-Path $tmp 'q.sql'
        [IO.File]::WriteAllText($f, $sql, [Text.Encoding]::ASCII)
        $args2 = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', (Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1'), '-SqlFile', $f)
        if ($Write) { $args2 += '-Write' }
        $out = & powershell.exe @args2 2>&1 | ForEach-Object { [string]$_ }
        if ($LASTEXITCODE -ne 0) { throw ('LAB_SQL_FAILED ' + ($out -join ' | ')) }
        return $out
    }
    # id, Target (SQL), Link (SQL), immagine.
    $fixtures = @(
        @(1, "'_self'", "'articoli.aspx?q=ksbt01'", 'Banner_HP_305.png'),
        @(2, "'_blank'", "'https://example.org/ksbt02?a=1&b=2'", 'Banner_ITEK_alimentatore_BD650w_1200x560.jpg'),
        @(3, "'_blank'", "'https://www.taikun.it/articoli.aspx?q=ksbt03'", 'Banner_ITEK_alimentatore_GF750w_1200x560.jpg'),
        @(4, "'_blank'", "''", 'Banner_PC_ricondizionati_1200x560 copia.png'),
        @(5, "'_parent'", "'articoli.aspx?q=ksbt05'", 'Banner_PC_ricondizionati_1200x560.png'),
        @(6, 'NULL', "'articolo.aspx?id=1'", 'Banner_PC_ricondizionati_EliteDesk_g3_1200x560.png'),
        @(7, "' _Blank '", "'https://example.org/ksbt07'", 'Banner_PC_ricondizionati_EliteDesk_g3_2_1200x560.png'),
        @(8, "'_parent'", "'java&#9;script:alert(1)'", 'Banner_philips_monitor_gaming_1200x560.png'),
        @(9, "'_parent'", "'http:outside.example/x'", 'banner-1.jpg'),
        @(10, "'_parent'", "CONCAT('/', CHAR(9), '/evil.example')", 'banner-2.jpg')
    )
    $cleanup = 'SET @ks_lab_uuid = ''1167ebae-d0c0-11f1-b348-9c7bef540c10''; SELECT IF(@@server_uuid = @ks_lab_uuid, 1, 1/0) AS lab_ok; DELETE FROM bannerv2 WHERE ID BETWEEN 900101 AND 900110;'
    $nt = '(si apre in una nuova scheda)'
    try {
        $ins = New-Object System.Collections.Generic.List[string]
        foreach ($x in $fixtures) { $ins.Add(("({0}, 1, 3, {1}, 'KSBT{2:00}', '{3}', {4}, {5})" -f (900100 + $x[0]), (1 + $x[0]), $x[0], $x[3], $x[2], $x[1])) }
        $null = Invoke-Lab ($cleanup + ' INSERT INTO bannerv2 (ID, AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Link, Target) VALUES ' + ($ins -join ', ') + ';') -Write
        $out = Join-Path $tmp 'home.html'
        $code = (& curl.exe --noproxy '*' -s --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' -o $out -w '%{http_code}' $BaseUrl) -join ''
        $html = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
        Check ($code -eq '200') ('L01 HOME del LAB: ' + $code)
        $slides = @{}
        foreach ($chunk in ($html -split '<div class="swiper-slide">')) {
            $m = [regex]::Match($chunk, '>(KSBT\d\d)</(h1|p)>')
            if ($m.Success) { $slides[$m.Groups[1].Value] = $chunk }
        }
        Check ($slides.Count -eq 10) ('L02 dieci banner di prova nella pagina: ' + $slides.Count)
        function Get-Media([string]$k) { if (-not $slides.ContainsKey($k)) { return '' }; return [regex]::Match($slides[$k], '<(a|div) [^>]*class="ks-home-hero-media"[^>]*>').Value }
        function Get-Cta([string]$k) { if (-not $slides.ContainsKey($k)) { return '' }; return [regex]::Match($slides[$k], '(?s)<div class="ks-home-hero-actions[^"]*">\s*<a [^>]*>.*?</a>').Value }
        $ext2 = '<a href="https://example.org/ksbt02?a=1&amp;b=2" class="ks-home-hero-media" target="_blank" rel="noopener" aria-label="KSBT02 ' + $nt + '">'
        Check ((Get-Media 'KSBT01') -eq '<div class="ks-home-hero-media">' -and (Get-Cta 'KSBT01') -eq '') ('L03 No Link: nessun collegamento e nessun pulsante: ' + (Get-Media 'KSBT01'))
        $c2 = Get-Cta 'KSBT02'
        Check ((Get-Media 'KSBT02') -eq $ext2) ('L04 Link Esterno: nuova scheda e noopener: ' + (Get-Media 'KSBT02'))
        Check ($c2.Contains("href='https://example.org/ksbt02?a=1&amp;b=2'") -and $c2.Contains(' target="_blank" rel="noopener">') -and $c2.Contains('<span>Scopri di pi&#249;</span><span class="visually-hidden"> ' + $nt + '</span>')) ('L05 pulsante esterno: ' + $c2)
        Check ((Get-Media 'KSBT03') -eq ('<a href="/articoli.aspx?q=ksbt03" class="ks-home-hero-media" target="_blank" rel="noopener" aria-label="KSBT03 ' + $nt + '">') -and (Get-Cta 'KSBT03').Contains('<span>Esplora il catalogo</span>')) ('L06 Link Esterno verso il proprio dominio: percorso del sito in una nuova scheda: ' + (Get-Media 'KSBT03'))
        Check ((Get-Media 'KSBT04') -eq '<a href="articoli.aspx" class="ks-home-hero-media" aria-label="KSBT04">') ('L07 Link Esterno vuoto: interno: ' + (Get-Media 'KSBT04'))
        Check ((Get-Media 'KSBT05') -eq '<a href="articoli.aspx?q=ksbt05" class="ks-home-hero-media" aria-label="KSBT05">' -and -not (Get-Cta 'KSBT05').Contains('target=')) ('L08 Link Interno invariato: ' + (Get-Media 'KSBT05'))
        Check ((Get-Media 'KSBT06') -eq '<a href="articolo.aspx?id=1" class="ks-home-hero-media" aria-label="KSBT06">' -and (Get-Cta 'KSBT06').Contains('<span>Vedi il prodotto</span>')) ('L09 Target NULL: interno: ' + (Get-Media 'KSBT06'))
        Check ((Get-Media 'KSBT07') -eq ('<a href="https://example.org/ksbt07" class="ks-home-hero-media" target="_blank" rel="noopener" aria-label="KSBT07 ' + $nt + '">')) ('L10 " _Blank ": esterno: ' + (Get-Media 'KSBT07'))
        foreach ($k in @('KSBT08', 'KSBT09', 'KSBT10')) {
            Check ((Get-Media $k) -eq ('<a href="articoli.aspx" class="ks-home-hero-media" aria-label="' + $k + '">') -and (Get-Cta $k).Contains("href='articoli.aspx'")) ('L11 link ostile al catalogo ' + $k + ': ' + (Get-Media $k))
        }
        Check (-not ($html -match '(?i)script:alert|outside\.example|evil\.example')) 'L12 nessun link ostile nella pagina'
    }
    finally {
        $null = Invoke-Lab $cleanup -Write
        $left = @(Invoke-Lab 'SELECT COUNT(*) AS n FROM bannerv2 WHERE ID BETWEEN 900101 AND 900110;')
        Check (($left -join ' ') -match '\b0\s*$') ('L13 banner di prova cancellati: ' + ($left -join ' '))
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failures.Count -gt 0) {
    foreach ($f in $failures) { Write-Output ('FAIL ' + $f) }
    Write-Output ('HOME_BANNER_TARGET_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    exit 1
}
Write-Output ('HOME_BANNER_TARGET_PASS checks=' + $passes)
exit 0
