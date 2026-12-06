[CmdletBinding()]
param(
    # Prove HTTP sul sito del LAB (anonimo, sola lettura, nessuna aggiunta al carrello).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # Fotografia dei risultati delle pagine con ricerca (numero trovati e ordine degli articoli) da confrontare dopo la modifica.
    [string]$CaptureBaseline,
    [string]$BaselineFile
)

# CATALOG-SEARCH-FACET-COUNT-1A - ricerca nel catalogo: gli elenchi dei filtri vedono gli stessi articoli dei risultati (06/12/2026).
# Prima le quattro query dei filtri (marche, tipologie, gruppi, sottogruppi) cercavano la parola solo in codice, EAN e titolo,
# i risultati anche in Descrizione2, DescrizioneLunga, marca e tassonomia: voci mancanti e conteggi in difetto.
# Ora BuildCatalogSearchWhere scrive la condizione dei risultati (testo identico a prima) e le query dei filtri filtrano per gli id
# trovati dalla stessa condizione sullo stesso listino, letti una volta per richiesta nel gestore Selecting (segnaposto -> id interi;
# errore -> filtri non mostrati, risultati invariati). Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
$script:failures = 0
function Check([bool]$condition, [string]$code) {
    if ($condition) { Write-Output ('PASS ' + $code) } else { Write-Output ('FAIL ' + $code); $script:failures++ }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    $out = $text.Replace($old, $new)
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}

# Testo della condizione dei risultati sulla stable 0fedd90b per 0, 1 e 2 parole (catturato compilando il codice di allora).
$Expected = @(
    ' AND (LOWER(COALESCE(Codice,'''')) LIKE ?qLike OR LOWER(COALESCE(Ean,'''')) LIKE ?qLike OR LOWER(COALESCE(Descrizione1,'''')) LIKE ?qLike OR LOWER(COALESCE(Descrizione2,'''')) LIKE ?qLike OR LOWER(COALESCE(DescrizioneLunga,'''')) LIKE ?qLike OR LOWER(COALESCE(MarcheDescrizione,'''')) LIKE ?qLike OR LOWER(CONCAT('' '',COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione1,''''))) LIKE CONCAT(''% '',?qExact,''%'') OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione1,''''))) LIKE ?qLike OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione2,''''))) LIKE ?qLike )',
    ' AND (LOWER(COALESCE(Codice,'''')) LIKE ?qLike OR LOWER(COALESCE(Ean,'''')) LIKE ?qLike OR LOWER(COALESCE(Descrizione1,'''')) LIKE ?qLike OR LOWER(COALESCE(Descrizione2,'''')) LIKE ?qLike OR LOWER(COALESCE(DescrizioneLunga,'''')) LIKE ?qLike OR LOWER(COALESCE(MarcheDescrizione,'''')) LIKE ?qLike OR LOWER(CONCAT('' '',COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione1,''''))) LIKE CONCAT(''% '',?qExact,''%'') OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione1,''''))) LIKE ?qLike OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione2,''''))) LIKE ?qLike OR LOWER(Codice)=?qt0 OR LOWER(Ean)=?qt0 OR LOWER(Codice) LIKE ?qtPrefix0 OR LOWER(Ean) LIKE ?qtPrefix0 OR LOWER(Descrizione1) LIKE ?qtLike0 OR LOWER(Descrizione2) LIKE ?qtLike0 OR LOWER(DescrizioneLunga) LIKE ?qtLike0 OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''''),'' '',IFNULL(Descrizione1,''''))) LIKE ?qtLike0 OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''''),'' '',IFNULL(Descrizione2,''''))) LIKE ?qtLike0 OR LOWER(CONCAT(IFNULL(SettoriDescrizione,''''),'' '',IFNULL(CategorieDescrizione,''''),'' '',IFNULL(TipologieDescrizione,''''),'' '',IFNULL(GruppiDescrizione,''''),'' '',IFNULL(SottogruppiDescrizione,''''))) LIKE ?qtLike0 )',
    ' AND (LOWER(COALESCE(Codice,'''')) LIKE ?qLike OR LOWER(COALESCE(Ean,'''')) LIKE ?qLike OR LOWER(COALESCE(Descrizione1,'''')) LIKE ?qLike OR LOWER(COALESCE(Descrizione2,'''')) LIKE ?qLike OR LOWER(COALESCE(DescrizioneLunga,'''')) LIKE ?qLike OR LOWER(COALESCE(MarcheDescrizione,'''')) LIKE ?qLike OR LOWER(CONCAT('' '',COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione1,''''))) LIKE CONCAT(''% '',?qExact,''%'') OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione1,''''))) LIKE ?qLike OR LOWER(CONCAT(COALESCE(MarcheDescrizione,''''),'' '',COALESCE(Descrizione2,''''))) LIKE ?qLike OR LOWER(Codice)=?qt0 OR LOWER(Ean)=?qt0 OR LOWER(Codice) LIKE ?qtPrefix0 OR LOWER(Ean) LIKE ?qtPrefix0 OR LOWER(Descrizione1) LIKE ?qtLike0 OR LOWER(Descrizione2) LIKE ?qtLike0 OR LOWER(DescrizioneLunga) LIKE ?qtLike0 OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''''),'' '',IFNULL(Descrizione1,''''))) LIKE ?qtLike0 OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''''),'' '',IFNULL(Descrizione2,''''))) LIKE ?qtLike0 OR LOWER(CONCAT(IFNULL(SettoriDescrizione,''''),'' '',IFNULL(CategorieDescrizione,''''),'' '',IFNULL(TipologieDescrizione,''''),'' '',IFNULL(GruppiDescrizione,''''),'' '',IFNULL(SottogruppiDescrizione,''''))) LIKE ?qtLike0 OR LOWER(Codice)=?qt1 OR LOWER(Ean)=?qt1 OR LOWER(Codice) LIKE ?qtPrefix1 OR LOWER(Ean) LIKE ?qtPrefix1 OR LOWER(Descrizione1) LIKE ?qtLike1 OR LOWER(Descrizione2) LIKE ?qtLike1 OR LOWER(DescrizioneLunga) LIKE ?qtLike1 OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''''),'' '',IFNULL(Descrizione1,''''))) LIKE ?qtLike1 OR LOWER(CONCAT(IFNULL(MarcheDescrizione,''''),'' '',IFNULL(Descrizione2,''''))) LIKE ?qtLike1 OR LOWER(CONCAT(IFNULL(SettoriDescrizione,''''),'' '',IFNULL(CategorieDescrizione,''''),'' '',IFNULL(TipologieDescrizione,''''),'' '',IFNULL(GruppiDescrizione,''''),'' '',IFNULL(SottogruppiDescrizione,''''))) LIKE ?qtLike1 )'
)
function Body([string]$vb, [string]$signature, [string]$end) {
    $i = $vb.IndexOf($signature)
    if ($i -lt 0) { return '' }
    $j = $vb.IndexOf($end, $i)
    return $vb.Substring($i, $j - $i)
}
# Compila la funzione presa dal sorgente e restituisce i testi per 0..2 parole; $null se manca o non compila.
function Build-Texts([string]$vb) {
    $fn = Body $vb 'Private Shared Function BuildCatalogSearchWhere(' 'End Function'
    if ($fn.Length -eq 0) { return $null }
    $src = "Imports System`nImports System.Text`nPublic Module KsSearchWhere`n" + $fn.Replace('Private Shared Function', 'Public Function') + "End Function`nEnd Module`n"
    $provider = New-Object Microsoft.VisualBasic.VBCodeProvider
    $cp = New-Object System.CodeDom.Compiler.CompilerParameters
    $cp.GenerateInMemory = $true
    [void]$cp.ReferencedAssemblies.Add('System.dll')
    $r = $provider.CompileAssemblyFromSource($cp, $src)
    if ($r.Errors.HasErrors) { return $null }
    $m = $r.CompiledAssembly.GetType('KsSearchWhere').GetMethod('BuildCatalogSearchWhere')
    return @(0, 1, 2 | ForEach-Object { [string]$m.Invoke($null, [object[]]@([int]$_)) })
}
# S01 condizione dei risultati: testo identico alla stable per 0, 1 e 2 parole.
function Test-Builder([string]$vb) {
    $t = Build-Texts $vb
    if ($null -eq $t) { return $false }
    foreach ($n in 0, 1, 2) { if ($t[$n] -cne $Expected[$n]) { return $false } }
    return $true
}
# S02 risultati e id dei filtri dalla stessa condizione; i filtri usano solo il segnaposto degli id.
function Test-Calls([string]$vb) {
    return ($vb.Contains('searchWhereMain = BuildCatalogSearchWhere(searchTokens.Count)') -and
            $vb.Contains('catalogSearchIdsSql = "SELECT DISTINCT vsuperarticoli.id FROM vsuperarticoli WHERE Nlistino=?NListino " & searchWhereMain') -and
            $vb.Contains('searchWhereFilters = " AND varticolibase.id IN (" & CatalogSearchIdsMarker & ") "') -and
            $vb.Contains('Private Const CatalogSearchIdsMarker As String = "/*ks-catalog-search-ids*/"') -and
            -not $vb.Contains('filtersWhereBuilder') -and -not $vb.Contains('mainWhereBuilder'))
}
# S03 il gestore Selecting dei cinque sds sostituisce il segnaposto (dopo l'annullamento per i prezzi) o annulla la query;
# gli id si leggono una volta per richiesta, solo interi, e un errore non fa cadere la pagina.
function Test-Handler([string]$vb) {
    $h = Body $vb 'Private Sub CatalogDataSource_Selecting(' 'End Sub'
    $f = Body $vb 'Private Function CatalogSearchIdList(' 'End Function'
    $cancel = $h.IndexOf("e.Cancel = True`n            Return`n        End If")
    $marker = $h.IndexOf('Contains(CatalogSearchIdsMarker)')
    return ($h.Contains('Handles sdsArticoli.Selecting, sdsMarche.Selecting, sdsTipologie.Selecting, sdsGruppo.Selecting, sdsSottogruppo.Selecting') -and
            $cancel -ge 0 -and $marker -gt $cancel -and
            $h.Contains("If ids Is Nothing Then`n                e.Cancel = True`n            Else`n                e.Command.CommandText = e.Command.CommandText.Replace(CatalogSearchIdsMarker, ids)") -and
            $f.Contains("If catalogSearchIdsCache Is Nothing Then`n            catalogSearchIdsCache = String.Empty") -and
            $f.Contains('ids.Add(Convert.ToInt64(reader.GetValue(0), CultureInfo.InvariantCulture).ToString(CultureInfo.InvariantCulture))') -and
            $f.Contains('catalogSearchIdsCache = If(ids.Count = 0, "NULL", String.Join(",", ids))') -and
            $f.Contains("Catch ex As Exception`n                catalogSearchIdsCache = String.Empty") -and
            $f.Contains('If catalogSearchIdsCache.Length = 0 Then Return Nothing'))
}

$vb = Read-Repo 'articoli.aspx.vb'
Check (Test-Builder $vb) 'S01 condizione dei risultati invariata (testo della stable per 0, 1 e 2 parole)'
Check (Test-Calls $vb) 'S02 id dei filtri dalla stessa condizione dei risultati, filtri solo con il segnaposto'
Check (Test-Handler $vb) 'S03 segnaposto sostituito nel gestore Selecting, id letti una volta, errore senza pagina in errore'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Calls (Mutate $vb 'WHERE Nlistino=?NListino " & searchWhereMain' 'WHERE Nlistino=?NListino "' 'M01')) 'M01 id senza la condizione della ricerca'
    Detected (Test-Builder (Mutate $vb "OR LOWER(COALESCE(DescrizioneLunga,'')) LIKE ?qLike " '' 'M02')) 'M02 DescrizioneLunga tolta'
    Detected (Test-Builder (Mutate $vb 'For i As Integer = 0 To tokenCount - 1' 'For i As Integer = 0 To tokenCount - 2' 'M03')) 'M03 ultima parola persa'
    Detected (Test-Builder (Mutate $vb 'sb.Append(")")' 'sb.Append(" )")' 'M04')) 'M04 parentesi finale cambiata'
    Detected (Test-Handler (Mutate $vb "If catalogSearchIdsCache Is Nothing Then`n            catalogSearchIdsCache = String.Empty" "If True Then`n            catalogSearchIdsCache = String.Empty" 'M05')) 'M05 id riletti a ogni query (nessuna memoria)'
    Detected (Test-Handler (Mutate $vb "If ids Is Nothing Then`n                e.Cancel = True" "If ids Is Nothing Then`n                ids = String.Empty" 'M06')) 'M06 errore degli id: query con IN () invece di annullare'
    Detected (Test-Handler (Mutate $vb 'sdsTipologie.Selecting, sdsGruppo.Selecting' 'sdsTipologie.Selecting' 'M07')) 'M07 gruppi senza gestore (segnaposto non sostituito)'
    Detected (Test-Handler (Mutate $vb "e.Cancel = True`n            Return`n        End If" "e.Cancel = True`n        End If" 'M08')) 'M08 id letti anche con i prezzi non disponibili'
}

if ($Lab -or $CaptureBaseline) {
    $base = $BaseUrl.TrimEnd('/') + '/articoli.aspx?'
    $uri = [Uri]$BaseUrl
    $resolve = $uri.Host + ':' + $uri.Port + ':127.0.0.1'
    $script:requests = 0
    function Get-Page([string]$qs) {
        $script:requests++
        $html = (& curl.exe -s -k --noproxy '*' --resolve $resolve -w "`nKSCODE=%{http_code}" ($base + $qs)) -join "`n"
        if ($html -notmatch 'KSCODE=200$') { throw ('HTTP_NOT_200 ' + $qs) }
        return $html
    }
    function Found([string]$h) {
        $m = [regex]::Match($h, 'lblTrovati">\s*-\s*([0-9.]+) prodott')
        if (-not $m.Success) { return 0 }
        return [int]($m.Groups[1].Value -replace '\.', '')
    }
    function Ids([string]$h) {
        $seen = New-Object 'System.Collections.Generic.List[string]'
        foreach ($m in [regex]::Matches($h, 'data-ks-id="([0-9]+)"')) { if (-not $seen.Contains($m.Groups[1].Value)) { $seen.Add($m.Groups[1].Value) } }
        return ($seen -join ',')
    }
    function Items([string]$h, [string]$key) {
        $r = [ordered]@{}
        foreach ($m in [regex]::Matches($h, 'data-ks-batch-key="' + $key + '" data-ks-batch-value=.([0-9]+).>\n<span>[\s\S]*?<small>([0-9]*)</small>')) {
            $r[$m.Groups[1].Value] = [int]('0' + $m.Groups[2].Value)
        }
        return $r
    }
    $SearchPages = @('q=cavo', 'q=hdmi', 'q=usb', 'q=caricatore', 'q=hdmi%20samsung', 'q=cavo&mr=391', 'q=cavo&mr=297', 'q=cavo&disponibile=1', 'q=zzqxwv')

    if ($CaptureBaseline) {
        $snap = [ordered]@{}
        foreach ($p in $SearchPages) { $h = Get-Page $p; $snap[$p] = ('' + (Found $h) + '|' + (Ids $h)) }
        ($snap | ConvertTo-Json) | Set-Content -Path $CaptureBaseline -Encoding ASCII
        Write-Output ('BASELINE_SAVED ' + $CaptureBaseline)
    }
    if ($Lab) {
        # L01 i risultati delle pagine con ricerca non cambiano (numero trovati e articoli della prima pagina nello stesso ordine).
        if ($BaselineFile) {
            $snap = Get-Content -Raw $BaselineFile | ConvertFrom-Json
            foreach ($p in $SearchPages) { $h = Get-Page $p; Check (($snap.$p) -eq ('' + (Found $h) + '|' + (Ids $h))) ('L01 risultati invariati ' + $p) }
        }
        # L02 per voci campione di ciascun filtro, con e senza un altro filtro scelto: Numero = risultati con la voce scelta.
        $keys = @('mr', 'tp', 'gr', 'sg')
        foreach ($start in @('q=cavo', 'q=hdmi', 'q=caricatore', 'q=cavo&mr=297', 'q=cavo&disponibile=1', 'q=hdmi&tp=FIRST')) {
            $startQs = $start
            if ($start.Contains('tp=FIRST')) {
                $tp0 = Items (Get-Page 'q=hdmi') 'tp'
                $startQs = 'q=hdmi&tp=' + @($tp0.Keys)[0]
            }
            $h = Get-Page $startQs
            foreach ($k in $keys) {
                $items = Items $h $k
                if ($items.Count -eq 0) { continue }
                $sorted = @($items.Keys | Sort-Object { - $items[$_] })
                $sample = @($sorted[0])
                if ($sorted.Count -gt 1) { $sample += $sorted[$sorted.Count - 1] }
                if ($sorted.Count -gt 2) { $sample += $sorted[[int]($sorted.Count / 2)] }
                foreach ($id in $sample) {
                    # La voce scelta sostituisce quella della stessa chiave gia scelta (filtro proprio tolto dalla query del filtro).
                    $qs = ([regex]::Replace($startQs, '&' + $k + '=[0-9]+', '')) + '&' + $k + '=' + $id
                    $got = Found (Get-Page $qs)
                    Check ($got -eq $items[$id]) ('L02 ' + $startQs + ' ' + $k + '=' + $id + ' Numero ' + $items[$id] + ' risultati ' + $got)
                }
            }
        }
        # L03 il caso del registro: EZVIZ nell'elenco di ?q=cavo; con EZVIZ scelta Tipologie contiene la 476 con 3.
        $mr = Items (Get-Page 'q=cavo') 'mr'
        Check ($mr.Contains('391')) 'L03 EZVIZ nell elenco Marche di q=cavo'
        $h = Get-Page 'q=cavo&mr=391'
        $tp = Items $h 'tp'
        Check ((Found $h) -eq 3 -and $tp.Contains('476') -and $tp['476'] -eq 3) 'L03 q=cavo&mr=391: 3 risultati, Tipologie 476 con 3'
        Write-Output ('LAB_REQUESTS=' + $script:requests)
    }
}

if ($script:failures -gt 0) { Write-Output ('RESULT=FAIL failures=' + $script:failures); exit 1 }
Write-Output 'RESULT=PASS'
