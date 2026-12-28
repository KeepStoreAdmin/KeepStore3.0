[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SkipPdf, [string]$KeepPdf = '')

# ORDER-WITHDRAWAL-PRINT-1A. Foglio stampabile del reso: classe vera App_Code/KeepStoreWithdrawalSheet.vb compilata ed eseguita con dati inventati,
# codice a barre riletto da un decodificatore scritto qui, PDF fatto da Edge col foglio di stile vero. Nessun database, nessuna rete. Solo ASCII (PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fails = New-Object 'System.Collections.Generic.List[string]'
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fails.Add($name) } }
$classPath = Join-Path $root 'App_Code\KeepStoreWithdrawalSheet.vb'
$cssPath = Join-Path $root 'Public\assets\keepstore\css\withdrawal-ui.css'
if (-not (Test-Path -LiteralPath $classPath)) { Write-Host 'WITHDRAWAL_SHEET FAIL: manca App_Code/KeepStoreWithdrawalSheet.vb'; exit 1 }
$class = [IO.File]::ReadAllText($classPath, $utf8)
$css = [IO.File]::ReadAllText($cssPath, $utf8)
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-sheet-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $work)

$harness = @'
Imports System
Imports System.IO
Imports System.Text
Module Harness
    Function Sample(products As Integer) As WithdrawalSheetData
        Dim d As New WithdrawalSheetData()
        d.LogoUrl = "logo.png" : d.LogoAlt = "Negozio" : d.CompanyName = "Negozio di prova S.r.l."
        d.CompanyRows.Add("Via Sede 1, 00100 Roma (RM)") : d.CompanyRows.Add("P.IVA 00000000000")
        d.SupportEmail = "info@example.test" : d.Reference = "R-7KQ4M-X2HPD" : d.OrderText = "n. 1234 del 2026"
        d.SentAt = New DateTime(2026, 12, 27, 23, 59, 58)
        d.ReturnAddress = "Via Magazzino 10" & vbLf & "00199 Roma (RM)" : d.CostText = "COSTO-DI-PROVA."
        d.Declaration = "DICHIARAZIONE-DI-PROVA" & vbLf & "Nome: Cliente Segreto"
        For i As Integer = 1 To products
            d.Products.Add(New WithdrawalSheetProduct() With {.Code = "COD-" & i.ToString("00"), .Description = "Prodotto numero " & i.ToString("00") & " con una descrizione piuttosto lunga che continua ancora e ancora per andare a capo nel foglio stampato", .Quantity = "1"})
        Next
        Return d
    End Function
    Sub Save(folder As String, name As String, d As WithdrawalSheetData)
        File.WriteAllText(Path.Combine(folder, name & ".html"), KeepStoreWithdrawalSheet.Html(d), New UTF8Encoding(False))
    End Sub
    Sub Main(a As String())
        Save(a(0), "p2", Sample(2)) : Save(a(0), "p0", Sample(0)) : Save(a(0), "p6", Sample(6)) : Save(a(0), "p30", Sample(30))
        Dim n As WithdrawalSheetData = Sample(1) : n.ReturnAddress = " " : Save(a(0), "noaddress", n)
        Dim m As WithdrawalSheetData = Sample(1) : m.SupportEmail = "" : m.LogoUrl = "" : Save(a(0), "nomail", m)
        Dim h As WithdrawalSheetData = Sample(1)
        Dim bad As String = """><script>x</script>&'"
        h.LogoUrl = bad : h.LogoAlt = bad : h.CompanyName = bad : h.CompanyRows.Add(bad) : h.SupportEmail = bad : h.Reference = bad : h.OrderText = bad
        h.ReturnAddress = bad : h.CostText = bad : h.Declaration = bad : h.Products(0).Code = bad : h.Products(0).Description = bad : h.Products(0).Quantity = bad
        Save(a(0), "hostile", h)
        Dim b As WithdrawalSheetData = Sample(1) : b.Reference = "R-" & ChrW(233) : Save(a(0), "badref", b)
        Console.WriteLine(KeepStoreWithdrawalSheet.ShipBy(New DateTime(2028, 2, 20, 0, 0, 1)).ToString("yyyy-MM-dd"))
        Console.WriteLine(If(KeepStoreWithdrawalSheet.Html(Nothing) = "", "vuoto", "pieno"))
    End Sub
End Module
'@

# ---- decodificatore Code 128 indipendente dalla classe: larghezze lette dal disegno
$table = '212222 222122 222221 121223 121322 131222 122213 122312 132212 221213 221312 231212 112232 122132 122231 113222 123122 123221 223211 221132 221231 213212 223112 312131 311222 321122 321221 312212 322112 322211 212123 212321 232121 111323 131123 131321 112313 132113 132311 211313 231113 231311 112133 112331 132131 113123 113321 133121 313121 211331 231131 213113 213311 213131 311123 311321 331121 312113 312311 332111 314111 221411 431111 111224 111422 121124 121421 141122 141221 112214 112412 122114 122411 142112 142211 241211 221114 413111 241112 134111 111242 121142 121241 114212 124112 124211 411212 421112 421211 212141 214121 412121 111143 111341 131141 114113 114311 411113 411311 113141 114131 311141 411131 211412 211214 211232'.Split(' ')
function Read-Code128([string]$path) {
    $bars = @([regex]::Matches($path, 'M(\d+) 0h(\d+)v40h-(\d+)z') | ForEach-Object { , @([int]$_.Groups[1].Value, [int]$_.Groups[2].Value) })
    if ($bars.Count -lt 4 -or $bars[0][0] -ne 10) { return 'MARGINE' }
    $w = New-Object 'System.Collections.Generic.List[int]'
    for ($i = 0; $i -lt $bars.Count; $i++) { $w.Add($bars[$i][1]); if ($i + 1 -lt $bars.Count) { $w.Add($bars[$i + 1][0] - $bars[$i][0] - $bars[$i][1]) } }
    if (($w.Count - 7) % 6 -ne 0 -or (($w.GetRange($w.Count - 7, 7)) -join '') -ne '2331112') { return 'FINE' }
    $v = @(); for ($i = 0; $i -lt $w.Count - 7; $i += 6) { $v += [array]::IndexOf($table, (($w.GetRange($i, 6)) -join '')) }
    if ($v[0] -ne 104 -or $v -contains -1) { return 'SIMBOLO' }
    $sum = 104; for ($i = 1; $i -lt $v.Count - 1; $i++) { $sum += $i * $v[$i] }
    if (($sum % 103) -ne $v[$v.Count - 1]) { return 'CONTROLLO' }
    return -join ($v[1..($v.Count - 2)] | ForEach-Object { [char]($_ + 32) })
}

$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
function Get-Problems([string]$source, [string]$name) {
    $d = Join-Path $work $name; [void](New-Item -ItemType Directory -Path $d)
    [IO.File]::WriteAllText((Join-Path $d 'c.vb'), $source, (New-Object Text.UTF8Encoding($true))); [IO.File]::WriteAllText((Join-Path $d 'h.vb'), $harness, (New-Object Text.UTF8Encoding($true)))
    $out = & $vbc /nologo /optionexplicit+ /imports:Microsoft.VisualBasic /target:exe /r:System.dll /r:System.Core.dll /r:System.Web.dll "/out:$(Join-Path $d 'h.exe')" (Join-Path $d 'c.vb') (Join-Path $d 'h.vb')
    if ($LASTEXITCODE -ne 0) { return @('NON COMPILA ' + ((@($out) | Where-Object { $_ -match 'error' } | Select-Object -First 3) -join ' ')) }
    $said = @(& (Join-Path $d 'h.exe') $d)
    $h = @{}; foreach ($k in 'p2', 'p0', 'p6', 'p30', 'noaddress', 'nomail', 'hostile', 'badref') { $h[$k] = [IO.File]::ReadAllText((Join-Path $d ($k + '.html')), $utf8) }
    $slip = { param($x) $i = $x.IndexOf('ks-sheet__cut--slip'); if ($i -lt 0) { return '' }; $e = $x.IndexOf('</section>', $i); return $x.Substring($i, $e - $i) }
    $label = { param($x) $i = $x.IndexOf('ks-sheet__cut--label'); if ($i -lt 0) { return '' }; $e = $x.IndexOf('</section>', $i); return $x.Substring($i, $e - $i) }
    $p = New-Object 'System.Collections.Generic.List[string]'
    $t = { param($ok, $n) if (-not $ok) { $p.Add($n) } }
    & $t ($said[0] -eq '2028-03-05') 'spedisci entro: 14 giorni, anno bisestile compreso'
    & $t ($said[1] -eq 'vuoto') 'senza dati nessun foglio'
    & $t ($h.p2.Contains('10/01/2027') -and $h.p2.Contains('27/12/2026')) 'date del foglio'
    $codes = @([regex]::Matches($h.p2, '<path class="ks-sheet__bars" d="([^"]+)"') | ForEach-Object { Read-Code128 $_.Groups[1].Value })
    & $t ($codes.Count -eq 2 -and $codes[0] -ceq 'R-7KQ4M-X2HPD' -and $codes[1] -ceq 'R-7KQ4M-X2HPD') ('due codici a barre leggibili: ' + ($codes -join ' '))
    & $t (-not $h.badref.Contains('ks-sheet__bars')) 'numero non stampabile: nessun codice a barre sbagliato'
    & $t (([regex]::Matches($h.p2, '<li class="ks-sheet__step">')).Count -eq 6 -and ([regex]::Matches($h.p2, 'viewBox="0 0 120 84"')).Count -eq 6) 'sei passi, ognuno col suo disegno'
    & $t (([regex]::Matches((& $slip $h.p30), 'COD-')).Count -eq 6 -and (& $slip $h.p30).Contains('altri 24 prodotti')) 'tagliando con 30 prodotti: sei righe e il resto contato'
    & $t (([regex]::Matches((& $slip $h.p6), 'COD-')).Count -eq 6 -and -not (& $slip $h.p6).Contains('altri')) 'tagliando con 6 prodotti: tutti'
    & $t (([regex]::Matches($h.p30, 'COD-')).Count -eq 36) 'il primo foglio elenca tutti i 30 prodotti'
    & $t ($h.p0.Contains('nella dichiarazione') -and -not $h.p0.Contains('<table')) 'senza righe: rimanda alla dichiarazione'
    & $t ((& $label $h.p2).Contains('Via Magazzino 10') -and -not (& $label $h.p2).Contains('Via Sede 1')) 'etichetta: indirizzo di reso, non la sede'
    & $t (-not (& $label $h.p2).Contains('Cliente Segreto') -and -not (& $slip $h.p2).Contains('Cliente Segreto')) 'nessun dato personale su etichetta e tagliando'
    & $t ((& $label $h.noaddress) -eq '' -and $h.noaddress.Contains('chiedici') -and (& $slip $h.noaddress).Length -gt 0) 'senza indirizzo: niente etichetta, il passo lo dice'
    & $t (-not $h.nomail.Contains('<img') -and -not $h.nomail.Contains(' a .') -and -not $h.nomail.Contains(' a :')) 'senza logo e senza e-mail nessun buco'
    & $t (-not $h.hostile.Contains('<script') -and -not $h.hostile.Contains('"">') -and $h.hostile.Contains('&lt;script&gt;')) 'testo ostile sempre codificato'
    & $t (([regex]::Matches($h.p2, 'DICHIARAZIONE-DI-PROVA')).Count -eq 1 -and $h.p2.Contains('COSTO-DI-PROVA.')) 'dichiarazione una volta, costo dalla regola del negozio'
    & $t ($h.p2 -notmatch '(?i)in negozio|ci pensiamo noi|obbligator' -and $h.p2 -match 'salvo diverso accordo') 'nessuna promessa in piu'
    & $t ($h.p2 -notmatch '(?i)<header|<h[1-6]|<footer|\sid=') 'niente titoli, testate o id doppi nella pagina'
    return $p.ToArray()
}

try {
    $problems = @(Get-Problems $class 'vera')
    foreach ($x in $problems) { Check $false $x }
    if ($problems.Count -eq 0) { Check $true 'classe vera: tutti i controlli del foglio' }

    $page = [IO.File]::ReadAllText((Join-Path $root 'recesso.aspx'), $utf8); $code = [IO.File]::ReadAllText((Join-Path $root 'recesso.aspx.vb'), $utf8)
    Check ($page.IndexOf('ID="litSheet"') -gt 0 -and $page.IndexOf('ID="litSheet"') -lt $page.IndexOf('<div class="ks-withdrawal">')) 'pagina: il foglio sta prima e fuori dal recesso'
    Check ($code -match 'If receipt\.StateId = 1 Then' -and $code.Contains('KeepStoreWithdrawalSheet.Html(')) 'pagina: foglio solo col recesso appena ricevuto'
    Check ($css -match '\.ks-sheet \{ display: none; \}' -and $css -match '\.ks-sheet ~ \.ks-withdrawal \{ display: none; \}') 'stile: a schermo non si vede, in stampa sostituisce la ricevuta'

    if (-not $SkipPdf) {
        $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (-not $edge) { Write-Host '  NON ESEGUITO il PDF: Edge non trovato' }
        else {
            foreach ($k in 'p2', 'p30') {
                $body = [IO.File]::ReadAllText((Join-Path $work ('vera\' + $k + '.html')), $utf8)
                $file = Join-Path $work ($k + '-pagina.html'); $pdf = Join-Path $work ($k + '.pdf')
                [IO.File]::WriteAllText($file, '<!doctype html><html lang="it"><meta charset="utf-8"><style>' + $css + '</style><body style="margin:0">' + $body + '<div class="ks-withdrawal">RICEVUTA-VECCHIA</div></body></html>', $utf8)
                $p = Start-Process -FilePath $edge -ArgumentList @('--headless=new', '--disable-gpu', '--no-first-run', ('--user-data-dir="' + (Join-Path $work ('edge-' + $k)) + '"'), '--no-pdf-header-footer', ('--print-to-pdf="' + $pdf + '"'), ('"' + ([Uri]$file).AbsoluteUri + '"')) -PassThru -WindowStyle Hidden
                if (-not $p.WaitForExit(60000)) { $p.Kill() }
                $ok = Test-Path -LiteralPath $pdf
                $n = 0; if ($ok) { $n = [regex]::Matches([Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($pdf)), '/Type\s*/Page[^s]').Count }
                Check ($ok -and $(if ($k -eq 'p2') { $n -eq 2 } else { $n -ge 3 -and $n -le 4 })) ('PDF ' + $k + ': pagine ' + $n)
                if ($KeepPdf -and $ok) { Copy-Item -LiteralPath $pdf -Destination $KeepPdf -Force }
            }
        }
    }

    if (-not $SkipMutants) {
        $mutants = @(
            @('cifra di controllo', 'Mod 103', 'Mod 101'),
            @('tredici giorni', 'AddDays(14)', 'AddDays(13)'),
            @('tagliando senza limite', 'SlipLines As Integer = 6', 'SlipLines As Integer = 600'),
            @('testo non codificato', 'Return HttpUtility.HtmlEncode(', 'Return ('),
            @('etichetta anche senza indirizzo', 'If hasAddress Then sb.Append(LabelHtml', 'If True Then sb.Append(LabelHtml'))
        foreach ($m in $mutants) {
            if (-not $class.Contains($m[1])) { Check $false ('mutante non applicabile: ' + $m[0]); continue }
            $r = @(Get-Problems $class.Replace($m[1], $m[2]) ('m' + [array]::IndexOf($mutants, $m)))
            Check ($r.Count -gt 0 -and $r[0] -notmatch 'NON COMPILA') ('mutante scoperto: ' + $m[0] + ' -> ' + ($r | Select-Object -First 1))
        }
    }
} finally { Start-Sleep -Milliseconds 300; Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
if ($fails.Count) { Write-Host ('WITHDRAWAL_SHEET FAIL ' + $fails.Count); exit 1 }
Write-Host 'WITHDRAWAL_SHEET PASS'
