[CmdletBinding()]
param([switch]$SkipMutants)

# LINK-SANITIZE-SITE-1A - filtro della descrizione HTML della scheda prodotto (App_Code\KeepStoreDescriptionHtml.vb, chiamato da articolo.aspx.vb).
# L'uscita si ricostruisce da zero (mai InnerHtml): tag e attributi della lista in minuscolo, valori fra virgolette doppie con " codificato, commenti mai,
# href/src decodificati una volta, controllati con StorefrontBannerLinkPolicy (relativo o http/https) e scritti codificati; id e name non ammessi;
# rel senza opener e con noopener su _blank. (A) prova unitaria con la grammatica dell'uscita. (B) sorgente. (C) mutanti.
# PDP-DESCRIPTION-CLASS-IMG-1A: class tolto; img con contratto proprio (icone si/no riconosciute sul percorso esatto, relativo stretto, base
# dell'applicazione), ogni altra immagine tolta; link rimasto vuoto non scritto. Mutanti anche su questo contratto.
# Nessuna rete, nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$hap = Join-Path $repo 'Bin\HtmlAgilityPack.dll'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { $p = Join-Path $repo $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return ([IO.File]::ReadAllText($p, $utf8)).Replace("`r`n", "`n").TrimStart([char]0xFEFF) }

$src = @{ helper = (Read-Repo 'App_Code\KeepStoreDescriptionHtml.vb'); policy = (Read-Repo 'App_Code\StorefrontBannerLinkPolicy.vb'); page = (Read-Repo 'articolo.aspx.vb') }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsDescHtml-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

# Esito: Compiled, Fails (righe FAIL), Ok (exit 0, nessun FAIL, ultima riga failures=0).
function Run-Unit([string]$helper) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $dir | Out-Null
    $a = Join-Path $dir 'KeepStoreDescriptionHtml.vb'; [IO.File]::WriteAllText($a, $helper, $utf8)
    $b = Join-Path $dir 'StorefrontBannerLinkPolicy.vb'; [IO.File]::WriteAllText($b, $src.policy, $utf8)
    Copy-Item -LiteralPath $hap -Destination (Join-Path $dir 'HtmlAgilityPack.dll')
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ /main:KeepStoreDescriptionHtmlHarness ('/out:' + $exe) /reference:System.dll /reference:System.Web.dll ('/reference:' + (Join-Path $dir 'HtmlAgilityPack.dll')) $a $b (Join-Path $PSScriptRoot 'KeepStoreDescriptionHtmlHarness.vb') 2>&1
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Ok = $false; Fails = @(); Lines = @(); Code = -1; Text = (@($out | Where-Object { [string]$_ -match 'error BC' }) -join ' ') } }
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    $fails = @($lines | Where-Object { $_ -like 'FAIL *' })
    $ok = ($code -eq 0) -and ($fails.Count -eq 0) -and ($lines.Count -gt 0) -and ($lines[$lines.Count - 1] -eq 'DESCRIPTION_HTML_UNIT failures=0')
    return [pscustomobject]@{ Compiled = $true; Ok = $ok; Fails = $fails; Lines = $lines; Code = $code; Text = '' }
}

function Get-SourceFailures($s) {
    $f = New-Object System.Collections.Generic.List[string]
    if ($s.helper -eq '') { $f.Add('B0 manca App_Code\KeepStoreDescriptionHtml.vb'); return $f }
    $code = (($s.helper -split "`n") | Where-Object { $_ -notmatch "^\s*'" }) -join "`n"
    if ($code -match '\.(InnerHtml|OuterHtml|WriteTo|WriteContentTo)\b') { $f.Add('B1 il filtro ricostruisce l''uscita: mai InnerHtml, OuterHtml o WriteTo di HtmlAgilityPack') }
    if ($code -notmatch 'StorefrontBannerLinkPolicy\.IsSafeLink\(' -or $code -notmatch 'StorefrontBannerLinkPolicy\.TryExternal\(') { $f.Add('B2 href e src passano da StorefrontBannerLinkPolicy (IsSafeLink o TryExternal)') }
    $page = (($s.page -split "`n") | Where-Object { $_ -notmatch "^\s*'" }) -join "`n"
    if ($page -match 'SanitizeHtmlAllowBasic|RemoveScriptBlocks|Function NormalizeDescriptionHtml') { $f.Add('B3 articolo.aspx.vb non ha piu un filtro proprio della descrizione') }
    if (([regex]::Matches($page, 'KeepStoreDescriptionHtml\.NormalizeDescription\(longValue\)')).Count -ne 2) { $f.Add('B4 i due chiamanti di articolo.aspx.vb usano KeepStoreDescriptionHtml.NormalizeDescription(longValue)') }
    return $f
}

try {
    Write-Host '(A) prova unitaria del filtro'
    if ($src.helper -eq '') { Add-Failure 'A0 manca App_Code\KeepStoreDescriptionHtml.vb' }
    else {
        $r = Run-Unit $src.helper
        if (-not $r.Compiled) { Add-Failure ('A0 compila: ' + $r.Text) }
        elseif (-not $r.Ok) { foreach ($x in $r.Fails) { Add-Failure ('A1 ' + $x) }; if ($r.Fails.Count -eq 0) { Add-Failure ('A1 esito incompleto (exit ' + $r.Code + ', manca DESCRIPTION_HTML_UNIT failures=0)') } }
        else { Write-Host ('  ok   A1 casi unitari: ' + @($r.Lines | Where-Object { $_ -like 'ok *' }).Count) }
    }
    Write-Host '(B) sorgente'
    $sf = @(Get-SourceFailures $src); foreach ($x in $sf) { Add-Failure $x }; if ($sf.Count -eq 0) { Write-Host '  ok   B controlli sul sorgente' }

    $mutants = @(
        @('uscita-innerhtml', 'Return output.ToString()', 'Return doc.DocumentNode.InnerHtml'),
        @('url-grezzo-in-uscita', 'AppendAttribute(output, name, HttpUtility.HtmlAttributeEncode(decoded))', 'AppendAttribute(output, name, raw)'),
        @('schema-non-controllato', 'If Not IsAllowedUrl(decoded) Then Continue For', 'If False Then Continue For'),
        @('virgolette-grezze', 'AppendAttribute(output, name, raw.Replace("""", "&quot;"))', 'AppendAttribute(output, name, raw)'),
        @('commenti-scritti', 'If node.NodeType = HtmlNodeType.Comment Then Return', 'If node.NodeType = HtmlNodeType.Comment Then output.Append(node.OuterHtml) : Return'),
        @('id-ammesso', '"href", "src", "alt", "title", "target", "rel"', '"href", "src", "alt", "title", "target", "rel", "id"'),
        @('class-ammesso', '"href", "src", "alt", "title", "target", "rel"', '"href", "src", "alt", "title", "class", "target", "rel"'),
        @('solo-nome-del-file', 'Dim key As String = absolute.AbsolutePath.ToLowerInvariant()', 'Dim key As String = "/images/icecat/" & IO.Path.GetFileName(absolute.AbsolutePath).ToLowerInvariant()'),
        @('query-copiata', 'Return appBase & entry(0)', 'Return appBase & entry(0) & absolute.Query'),
        @('base-ignorata-icone', 'Return appBase & entry(0)', 'Return "/" & entry(0)'),
        @('base-ignorata-relativi', 'Return If(rooted, "/" & path, appBase & path)', 'Return If(rooted, "/" & path, "/" & path)'),
        @('relativo-qualsiasi-estensione', 'If dot <= 0 OrElse Not ImageExtensions.Contains(last.Substring(dot + 1)) Then Return Nothing', 'If dot < -1 Then Return Nothing'),
        @('segmenti-con-punti', 'If segments(i).Length = 0 OrElse segments(i).IndexOf("."c) >= 0 Then Return Nothing', 'If False Then Return Nothing'),
        @('caratteri-liberi', 'ch = "("c OrElse ch = ")"c) Then Return Nothing', 'ch = "("c OrElse ch = ")"c OrElse True) Then Return Nothing'),
        @('alt-come-testo', 'If source Is Nothing Then Return', 'If source Is Nothing Then output.Append(HttpUtility.HtmlEncode(node.GetAttributeValue("alt", ""))) : Return'),
        @('alt-predefinito-tolto', 'defaultAlt = entry(1)', 'defaultAlt = Nothing'),
        @('secondo-src', "raw = If(attribute.Value, String.Empty)`n                Exit For", 'raw = If(attribute.Value, String.Empty)'),
        @('link-vuoto-scritto', 'If tag = "a" AndAlso inner.ToString().Trim().Length = 0 Then Return', 'If False Then Return'),
        @('noopener-tolto', 'If isBlank AndAlso isLink AndAlso Not relTokens.Contains("noopener") Then relTokens.Add("noopener")', 'If False Then relTokens.Add("noopener")'),
        @('opener-tenuto', 'relTokens.RemoveAll(Function(t) String.Equals(t, "opener", StringComparison.OrdinalIgnoreCase))', 'relTokens.RemoveAll(Function(t) False)'),
        @('primo-attributo-non-vince', 'If Not seen.Add(name) Then Continue For', 'seen.Add(name)'),
        @('script-dentro-testo', 'If IsDropped(child) Then Continue For', 'If False Then Continue For')
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(C) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            if (-not $src.helper.Contains($m[1])) { Add-Failure ('mutante ' + $m[0] + ': testo non trovato'); continue }
            $cur = @{ helper = $src.helper.Replace($m[1], $m[2]); policy = $src.policy; page = $src.page }
            $how = ''
            if (@(Get-SourceFailures $cur).Count -gt 0) { $how = 'sorgente' }
            $mr = Run-Unit $cur.helper
            if (-not $mr.Compiled) { if ($how -eq '') { Add-Failure ('mutante ' + $m[0] + ' non compila (uccisione falsa): ' + $mr.Text); continue } }
            elseif (-not $mr.Ok) { $how = ($how + ' comportamento').Trim() }
            if ($how -ne '') { $killed++; Write-Host ('  ok   mutante ' + $m[0] + ' ucciso (' + $how + ')') } else { Add-Failure ('mutante ' + $m[0] + ' SOPRAVVISSUTO') }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }
} finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($failures.Count -gt 0) { Write-Host ('DESCRIPTION_HTML FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'DESCRIPTION_HTML PASS'
