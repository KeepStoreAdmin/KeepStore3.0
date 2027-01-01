[CmdletBinding()]
param([switch]$SkipMutants)

# SUGGEST-PRICE-INTENT-1A. Nei suggerimenti della ricerca un numero e un prezzo solo se accanto c'e "euro" o il simbolo dell'euro.
# Compila App_Code\KeepStoreSearchPriceIntent.vb da sola (classe pura) e prova una tabella di ricerche; poi controlla che
# search_suggest.aspx.vb la usi e non abbia piu le vecchie espressioni. Nessun database, nessun sito. Solo ASCII (l'euro e [char]0x20AC).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$classPath = Join-Path $root 'App_Code\KeepStoreSearchPriceIntent.vb'
$pagePath = Join-Path $root 'search_suggest.aspx.vb'
if (-not (Test-Path -LiteralPath $classPath)) { Write-Host 'SUGGEST_PRICE_INTENT FAIL: manca App_Code\KeepStoreSearchPriceIntent.vb'; exit 1 }
$E = [string][char]0x20AC
$U = [string][char]0x00F9
$source = [IO.File]::ReadAllText($classPath, [Text.Encoding]::UTF8)
$page = [IO.File]::ReadAllText($pagePath, [Text.Encoding]::UTF8)

# ricerca, minimo atteso, massimo atteso, testo atteso (spazi compattati)
$cases = @(
    @('tv da 55', 0, 0, 'tv da 55'),
    @('iphone 15 pro max 256', 0, 0, 'iphone 15 pro max 256'),
    @('scheda 16 gb', 0, 0, 'scheda 16 gb'),
    @('ssd 1 tb', 0, 0, 'ssd 1 tb'),
    @('cavo 2 metri', 0, 0, 'cavo 2 metri'),
    @('mouse sotto 20', 0, 0, 'mouse sotto 20'),
    @('filtro euro 6', 0, 0, 'filtro euro 6'),
    @('filtro 20 europeo', 0, 0, 'filtro 20 europeo'),
    @('ada1234', 0, 0, 'ada1234'),
    @('max8 min6', 0, 0, 'max8 min6'),
    @('ada1234 euro', 0, 0, 'ada1234 euro'),
    @('tv da 55 a 65', 0, 0, 'tv da 55 a 65'),
    @('scheda 16 euro', 0, 16, 'scheda'),
    @('mouse sotto 20 euro', 0, 20, 'mouse'),
    @('cuffie 50 euro', 0, 50, 'cuffie'),
    @('cuffie da 50 euro', 0, 50, 'cuffie da'),
    @(('cuffie ' + $E + ' 49,90'), 0, 49.90, 'cuffie'),
    @(('cuffie 20' + $E), 0, 20, 'cuffie'),
    @('notebook da 500 a 800 euro', 500, 800, 'notebook'),
    @('notebook tra 800 e 500 euro', 500, 800, 'notebook'),
    @(('monitor oltre 200 ' + $E), 200, 0, 'monitor'),
    @('monitor non oltre 200 euro', 0, 200, 'monitor'),
    @('monitor oltre i 200 euro', 200, 0, 'monitor'),
    @(('tablet pi' + $U + ' di 100 euro'), 100, 0, 'tablet'),
    @('tablet almeno 100 euro massimo 300 euro', 100, 300, 'tablet'),
    @('notebook 1.000 euro', 0, 1000, 'notebook'),
    @('ssd 1.234,56 euro', 0, 1234.56, 'ssd'),
    @('cavo 20 euro 120 cm', 0, 20, 'cavo 120 cm'),
    @('telefono massimo 500 euro solo disponibili', 0, 500, 'telefono solo disponibili'),
    @('toner 0 euro', 0, 0, 'toner 0 euro'),
    @('monitor da 100 euro a 144hz', 0, 100, 'monitor da a 144hz'),
    @('ssd da 256gb a 90 euro', 0, 90, 'ssd da 256gb a')
)

function Invoke-Table([string]$code, [string]$tag) {
    $ns = 'KsPi' + [Guid]::NewGuid().ToString('N')
    $wrapped = 'Namespace ' + $ns + "`r`n" + ($code -replace '(?m)^Option (Strict|Explicit) On\s*$', '' -replace '(?m)^Imports .*$', '') + "`r`nEnd Namespace"
    $wrapped = "Option Strict On`r`nOption Explicit On`r`nImports System`r`nImports System.Globalization`r`nImports System.Text.RegularExpressions`r`n" + $wrapped
    try { Add-Type -Language VisualBasic -TypeDefinition $wrapped -ErrorAction Stop } catch { return @('COMPILE ' + $tag + ': ' + $_.Exception.Message) }
    $type = [Type]($ns + '.KeepStoreSearchPriceIntent')
    $fail = New-Object 'Collections.Generic.List[string]'
    foreach ($c in $cases) {
        $args3 = @([string]$c[0], [decimal]0, [decimal]0)
        $text = [string]$type.GetMethod('Extract').Invoke($null, $args3)
        $text = ([regex]::Replace($text, '\s+', ' ')).Trim()
        if ([decimal]$args3[1] -ne [decimal]$c[1] -or [decimal]$args3[2] -ne [decimal]$c[2] -or $text -ne [string]$c[3]) {
            $fail.Add(('"' + ($c[0] -replace $E, 'EUR') + '": min ' + $args3[1] + ' max ' + $args3[2] + ' testo "' + ($text -replace $E, 'EUR') + '" (attesi ' + $c[1] + ', ' + $c[2] + ', "' + $c[3] + '")'))
        }
    }
    return $fail.ToArray()
}

$exit = 0
$r = @(Invoke-Table $source 'base')
foreach ($f in $r) { Write-Host ('  FAIL ' + $f) }
if ($r.Count -gt 0) { $exit = 1 } else { Write-Host ('  ok   ' + $cases.Count + ' ricerche') }

# La pagina usa la classe e non ha piu le vecchie espressioni.
$checks = @(
    @('S01 la pagina chiama la classe', $page.Contains('KeepStoreSearchPriceIntent.Extract(')),
    @('S02 vecchia espressione del massimo assente', (-not $page.Contains('(?:sotto|entro|max|massimo|fino a|meno di|non oltre)\s*(?:'))),
    @('S03 vecchia espressione del minimo assente', (-not $page.Contains('(?:da|oltre|min|minimo)\s*(?:'))),
    @('S04 max ed euro non tolti dal testo', (-not ($page -match '\\b\(sotto\|entro\|max\|massimo\|fino\|meno\|oltre\|euro\|eur\|'))),
    @('S05 token allargati dal testo ripulito quando c''e un prezzo', $page.Contains('ExpandSearchTokens(tokens, If(intent.HasPrice, intent.SearchText, query))')),
    @('S06 prezzo dedotto in conflitto scartato', $page.Contains('intent.HasPrice = False'))
)
foreach ($c in $checks) { if (-not $c[1]) { Write-Host ('  FAIL ' + $c[0]); $exit = 1 } }

$seen = 0
if ($exit -eq 0 -and -not $SkipMutants) {
    $mutants = @(
        @('M1 valuta facoltativa dopo il numero', 'Private Const CurAfter As String = "\s*" & Cur & "(?!\w)"', 'Private Const CurAfter As String = "\s*" & Cur & "?(?!\w)"'),
        @('M2 confine dopo la valuta tolto', 'Private Const CurAfter As String = "\s*" & Cur & "(?!\w)"', 'Private Const CurAfter As String = "\s*" & Cur'),
        @('M3 migliaia non gestite', 'If ThousandsRx.IsMatch(s) Then s = s.Replace(".", String.Empty)', ''),
        @('M4 da come minimo', '"\b(?:oltre|sopra|almeno|', '"\b(?:da|oltre|sopra|almeno|'),
        @('M5 confine prima del numero tolto', '"(?<![\w.,])(?<"', '"(?<"'),
        @('M6 si toglie tutto il testo uguale', 'Return text.Remove(m.Index, m.Length).Insert(m.Index, " ")', 'Return text.Replace("20", " ").Remove(0, 0)')
    )
    foreach ($m in $mutants) {
        if (-not $source.Contains($m[1])) { Write-Host ('  FAIL ' + $m[0] + ': punto di mutazione non trovato'); $exit = 1; break }
        $mr = @(Invoke-Table ($source.Replace($m[1], $m[2])) $m[0])
        if ($mr.Count -eq 0 -or ([string]$mr[0]).StartsWith('COMPILE')) { Write-Host ('  FAIL ' + $m[0] + ': mutazione non vista ' + ($mr -join ' ')); $exit = 1; break }
        $seen++
    }
}
if ($exit -eq 0) { Write-Host ('SUGGEST_PRICE_INTENT PASS (' + $seen + ' mutazioni viste)') } else { Write-Host 'SUGGEST_PRICE_INTENT FAIL' }
exit $exit
