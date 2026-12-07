[CmdletBinding()]
param(
    # Regola da provare (predefinita: quella del repository); serve a vederla rossa su un testo senza la classe.
    [string]$RulePath = ''
)

# PDP-BUNDLE-SIMILAR-1A - regole di "Spesso acquistati insieme" (07/12/2026).
# Decisioni del PO: solo articoli da abbinare; prima gli abbinamenti scritti a mano, poi quelli automatici senza articoli
# dello stesso tipo del prodotto; restano i colori diversi della stessa serie (toner, cartucce). Gruppo di 4 al massimo,
# prodotto compreso, tutti acquistabili. La classe App_Code/ProductBundleRules.vb si compila da sola con una sonda e si
# confrontano le sequenze esatte (id:TCid) di 12 casi; poi 9 mutazioni del meccanismo devono essere rilevate. Solo ASCII.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
if ($RulePath -eq '') { $RulePath = Join-Path $repoRoot 'App_Code/ProductBundleRules.vb' }
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Add-Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}

# Articolo della sonda: id:TCid:acquistabile:tipologia:categoria:colore:sigla in comune con il prodotto.
$probeTemplate = @'
Public Class KsBundleItem__N__
    Public Id As Integer
    Public Tcid As Integer
    Public Buy As Boolean
    Public Tip As Integer
    Public Cat As Integer
    Public Color As String
    Public Series As Boolean
End Class
Public NotInheritable Class KsBundleProbe__N__
    Private Shared Function ParseItem(spec As String) As KsBundleItem__N__
        Dim p As String() = spec.Split(":"c)
        Dim it As New KsBundleItem__N__()
        it.Id = CInt(p(0)) : it.Tcid = CInt(p(1)) : it.Buy = (p(2) = "1") : it.Tip = CInt(p(3)) : it.Cat = CInt(p(4))
        it.Color = p(5) : it.Series = (p(6) = "1")
        Return it
    End Function
    Private Shared Function ParseLists(spec As String) As List(Of IEnumerable(Of KsBundleItem__N__))
        Dim lists As New List(Of IEnumerable(Of KsBundleItem__N__))()
        If String.IsNullOrEmpty(spec) Then Return lists
        For Each part As String In spec.Split("|"c)
            Dim items As New List(Of KsBundleItem__N__)()
            If part <> "" Then
                For Each itemSpec As String In part.Split(","c)
                    items.Add(ParseItem(itemSpec))
                Next
            End If
            lists.Add(items)
        Next
        Return lists
    End Function
    Public Shared Function Run(currentSpec As String, explicitSpec As String, automaticSpec As String) As String
        Dim cur As KsBundleItem__N__ = ParseItem(currentSpec)
        Dim result As List(Of KsBundleItem__N__) = __RULES__.Compose(Of KsBundleItem__N__)(cur, ParseLists(explicitSpec), ParseLists(automaticSpec),
            Function(x As KsBundleItem__N__) x.Id.ToString() & ":" & x.Tcid.ToString(),
            Function(x As KsBundleItem__N__) x.Buy,
            Function(x As KsBundleItem__N__) __RULES__.IsAutomaticAllowed(cur.Id, cur.Tip, cur.Cat, cur.Color, x.Id, x.Tip, x.Cat, x.Color, x.Series))
        Dim keys As New List(Of String)()
        For Each it As KsBundleItem__N__ In result
            keys.Add(it.Id.ToString() & ":" & it.Tcid.ToString())
        Next
        Return String.Join(",", keys.ToArray())
    End Function
End Class
'@

# Casi: nome, prodotto, liste scritte a mano (| separa le liste), liste automatiche, sequenza attesa.
$cases = @(
    @('C01 prodotto non acquistabile: nessun gruppo', '1:0:0:5:7::0', '2:0:1:9:8::0', '3:0:1:6:8::0', ''),
    @('C02 precedenza: scritti a mano, nell''ordine, poi automatici; tetto 4', '1:0:1:5:7::0', '2:0:1:9:8::0|3:0:1:9:8::0', '4:0:1:6:8::0,5:0:1:6:8::0', '1:0,2:0,3:0,4:0'),
    @('C03 scritto a mano della stessa tipologia tenuto', '1:0:1:5:7::0', '2:0:1:5:7::0', '', '1:0,2:0'),
    @('C04 automatico della stessa tipologia escluso, tipologia diversa tenuta', '1:0:1:5:7::0', '', '2:0:1:5:9::0,3:0:1:6:7::0', '1:0,3:0'),
    @('C05 candidato senza tipologia: stessa categoria esclusa, altra categoria tenuta', '1:0:1:5:7::0', '', '2:0:1:0:7::0,3:0:1:0:8::0', '1:0,3:0'),
    @('C06 prodotto senza tipologia ne categoria: nessun automatico', '1:0:1:0:0::0', '2:0:1:5:7::0', '3:0:1:6:8::0', '1:0,2:0'),
    @('C07 prodotto senza tipologia: decide la categoria', '1:0:1:0:7::0', '', '2:0:1:9:7::0,3:0:1:9:8::0', '1:0,3:0'),
    @('C08 altri colori della stessa serie ammessi', '1:0:1:5:7:BLACK:0', '', '2:0:1:5:7:CYAN:1,3:0:1:5:7:MAGENTA:1', '1:0,2:0,3:0'),
    @('C09 stesso colore, nessuna sigla in comune o colore assente: esclusi', '1:0:1:5:7:BLACK:0', '', '2:0:1:5:7:BLACK:1,3:0:1:5:7:CYAN:0,4:0:1:5:7::1', '1:0'),
    @('C10 varianti sorelle escluse anche di altro colore', '1:10:1:5:7:BLACK:0', '', '1:11:1:5:7:CYAN:1,1:12:1:9:9::0', '1:10'),
    @('C11 ogni articolo una volta sola', '1:0:1:5:7::0', '1:0:1:5:7::0,2:0:1:9:8::0,2:0:1:9:8::0', '2:0:1:6:8::0', '1:0,2:0'),
    @('C12 non acquistabili saltati in tutte le liste; tetto 4', '1:0:1:5:7::0', '2:0:0:9:8::0,3:0:1:9:8::0', '4:0:0:6:8::0,5:0:1:6:8::0,6:0:1:6:8::0,7:0:1:6:8::0', '1:0,3:0,5:0,6:0')
)

$script:compileIndex = 0
function Test-Rules([string]$source) {
    if ($source -eq '' -or -not $source.Contains('Public NotInheritable Class ProductBundleRules')) { return 'NO_SOURCE' }
    $script:compileIndex++
    $n = [string]$script:compileIndex
    $rulesName = 'KsProductBundleRulesProbe' + $n
    $text = $source.Replace('Class ProductBundleRules', 'Class ' + $rulesName) + "`r`n" + $probeTemplate.Replace('__N__', $n).Replace('__RULES__', $rulesName)
    try { Add-Type -TypeDefinition $text -Language VisualBasic | Out-Null } catch { return 'NO_COMPILE' }
    $probe = [type]('KsBundleProbe' + $n)
    if (([type]$rulesName)::MaxItems -ne 4) { return 'MAX_ITEMS' }
    foreach ($c in $cases) {
        $got = $probe::Run($c[1], $c[2], $c[3])
        if ($got -cne $c[4]) { return ($c[0] + ' -> ' + $got) }
    }
    return 'OK'
}

$rule = ''
if (Test-Path -LiteralPath $RulePath) { $rule = [IO.File]::ReadAllText($RulePath) }
$r = Test-Rules $rule
Add-Check ($r -eq 'OK') ('S01 regole del gruppo sui 12 casi (' + $r + ')')
if ($r -eq 'OK') {
    # Ogni mutazione: sostituzioni in sequenza (da, a); ognuna deve trovare il suo testo.
    $mutants = @(
        @('M1 precedenza invertita', @(@('explicitLists, keyOf, isPurchasable, Nothing)', '@@SWAP@@'), @('automaticLists, keyOf, isPurchasable, isAutomaticAllowed)', 'explicitLists, keyOf, isPurchasable, Nothing)'), @('@@SWAP@@', 'automaticLists, keyOf, isPurchasable, isAutomaticAllowed)'))),
        @('M2 tetto 3', @(,@('Public Const MaxItems As Integer = 4', 'Public Const MaxItems As Integer = 3'))),
        @('M3 filtro applicato agli abbinamenti scritti a mano', @(,@('explicitLists, keyOf, isPurchasable, Nothing)', 'explicitLists, keyOf, isPurchasable, isAutomaticAllowed)'))),
        @('M4 filtro degli automatici saltato', @(,@('automaticLists, keyOf, isPurchasable, isAutomaticAllowed)', 'automaticLists, keyOf, isPurchasable, Nothing)'))),
        @('M5 prodotto senza tipologia ne categoria con automatici', @(,@('If currentTipologia <= 0 AndAlso currentCategory <= 0 Then Return False', ''))),
        @('M6 eccezione dei colori tolta', @(,@('Return IsOtherColorOfSeries(currentColor, candidateColor, sharesSeriesToken)', 'Return False'))),
        @('M7 variante sorella ammessa', @(,@('If candidateId = currentId Then Return False', ''))),
        @('M8 ripiego sulla categoria tolto', @(,@('Return currentCategory > 0 AndAlso candidateCategory = currentCategory', 'Return False'))),
        @('M9 acquistabilita non controllata nelle liste', @(,@('If Not isPurchasable(item) Then Continue For', '')))
    )
    foreach ($m in $mutants) {
        $mutated = $rule
        $anchorMissing = $false
        foreach ($step in $m[1]) {
            if (-not $mutated.Contains($step[0])) { $anchorMissing = $true; break }
            $mutated = $mutated.Replace($step[0], $step[1])
        }
        if ($anchorMissing) { $failures.Add('MUTATION_ANCHOR_MISSING ' + $m[0]); continue }
        Add-Check ((Test-Rules $mutated) -ne 'OK') ($m[0] + ' non rilevata')
    }
}

if ($failures.Count -gt 0) {
    Write-Output ('PRODUCT_BUNDLE_RULES_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    foreach ($f in $failures) { Write-Output (' - ' + $f) }
    exit 1
}
Write-Output ('PRODUCT_BUNDLE_RULES_PASS checks=' + $passes)
exit 0
