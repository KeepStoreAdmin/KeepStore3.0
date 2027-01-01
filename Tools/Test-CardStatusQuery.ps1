[CmdletBinding()]
param([switch]$SkipMutations, [string]$OnlyMutants = '')

# SITE-CARD-STATUS-QUERY-1A. Il sito chiede alla banca l'esito delle carte rimaste senza risposta: lettura della risposta, collegamento, giri del controllo.
# Compila tutto App_Code con Tools\CardStatusQueryHarness.vb: banca finta su questo computer e MySQL privato e temporaneo. Nessuna chiamata alla banca vera, nessun LAB.
# La creazione vera dell'ordine si prova sul LAB in Test-BancaSellaPayFirst.ps1 (L30-L33). Le mutazioni tolgono una difesa ciascuna. Solo ASCII.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-card-query-' + [Guid]::NewGuid().ToString('N'))
$db = 'prova_domanda'
$references = @(); $redirects = ''
foreach ($dll in @(Get-ChildItem -LiteralPath (Join-Path $root 'Bin') -Filter *.dll)) {
    try { $n = [Reflection.AssemblyName]::GetAssemblyName($dll.FullName) } catch { continue }
    $references += '/r:"' + $dll.FullName + '"'
    $token = [BitConverter]::ToString($n.GetPublicKeyToken()).Replace('-', '').ToLowerInvariant()
    if ($token -and $dll.Name -ne 'MySql.Data.dll') { $redirects += '<dependentAssembly><assemblyIdentity name="' + $n.Name + '" publicKeyToken="' + $token + '"/><bindingRedirect oldVersion="0.0.0.0-' + $n.Version + '" newVersion="' + $n.Version + '"/></dependentAssembly>' }
}
$framework = 'System', 'System.Data', 'System.Configuration', 'System.Web', 'System.Web.Extensions', 'System.Drawing', 'System.Xml', 'System.Xml.Linq', 'System.Core', 'System.Runtime.Serialization', 'System.Security', 'System.Net.Http', 'System.Web.Services' | ForEach-Object { '/r:' + $_ + '.dll' }

function Start-Compile([string]$id, [string]$file, [string]$old, [string]$new) {
    $dir = Join-Path $work $id
    $null = New-Item -ItemType Directory -Path $dir -Force
    $sources = @(Get-ChildItem -LiteralPath (Join-Path $root 'App_Code') -Filter *.vb -File | Where-Object { $_.Name -ne $file } | ForEach-Object { '"' + $_.FullName + '"' })
    if ($file) {
        $text = [IO.File]::ReadAllText((Join-Path $root ('App_Code\' + $file))).Replace("`r`n", "`n")
        if (([regex]::Matches($text, [regex]::Escape($old))).Count -ne 1) { throw "mutazione ${id}: punto non univoco" }
        [IO.File]::WriteAllText((Join-Path $dir $file), $text.Replace($old, $new))
        $sources += '"' + (Join-Path $dir $file) + '"'
    }
    $list = @('/nologo', '/target:exe', '/optioninfer+', '/main:CardStatusQuery', ('/out:"' + (Join-Path $dir 'p.exe') + '"'), '/imports:System,System.Web,System.Collections.Generic,System.Configuration,Microsoft.VisualBasic') + $framework + $references +
        @('"' + (Join-Path $PSScriptRoot 'CardStatusQueryHarness.vb') + '"') + $sources
    [IO.File]::WriteAllLines((Join-Path $dir 'list.rsp'), [string[]]$list)
    [IO.File]::WriteAllText((Join-Path $dir 'p.exe.config'), '<configuration><connectionStrings><clear/><add name="EntropicConnectionString" connectionString="x"/></connectionStrings><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' + $redirects + '</assemblyBinding></runtime></configuration>')
    Copy-Item (Join-Path $root 'Bin\*.dll') $dir
    $i = New-Object Diagnostics.ProcessStartInfo
    $i.FileName = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'; $i.Arguments = '/noconfig @"' + (Join-Path $dir 'list.rsp') + '"'
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true
    $p = [Diagnostics.Process]::Start($i)
    return @{ Id = $id; Dir = $dir; Process = $p; Output = $p.StandardOutput.ReadToEndAsync() }
}
function Invoke-Variant($c) {
    $c.Process.WaitForExit()
    if ($c.Process.ExitCode -ne 0) { throw ('compilazione ' + $c.Id + ': ' + (($c.Output.Result -split "`n" | Where-Object { $_ -match 'error' } | Select-Object -First 8) -join "`n")) }
    $ErrorActionPreference = 'Continue'
    $null = Invoke-PrivateSql 'DELETE FROM bancasella_checkout_tentativi; DELETE FROM bancasella_log;' -Write
    $lines = @(& (Join-Path $c.Dir 'p.exe') $script:PmPipe $db 2>&1 | ForEach-Object { [string]$_ })
    return @{ Exit = $LASTEXITCODE; Lines = $lines }
}

# La tabella dei tentativi nasce dallo script gia consegnato.
$doc = [IO.File]::ReadAllText((Join-Path $root 'docs\BANCASELLA_PAY_FIRST_DB_SCRIPTS.md'))
$made = [regex]::Match($doc, "'(CREATE TABLE IF NOT EXISTS bancasella_checkout_tentativi .*?)', 'SELECT \* FROM information_schema")
if (-not $made.Success) { throw 'struttura dei tentativi non trovata' }
$schema = $made.Groups[1].Value.Replace("''", "'") + @'
;
CREATE TABLE bancasella_impostazioni_azienda (id INT AUTO_INCREMENT PRIMARY KEY, AziendeId INT, PagamentiTipoId INT, shopLogin VARCHAR(50), Attivo INT);
INSERT INTO bancasella_impostazioni_azienda (AziendeId, shopLogin) VALUES (1,'KSTEST'),(1,'KSNO'),(1,'KSOFF'),(2,'KSALTRO');
CREATE TABLE bancasella_log (idLog INT AUTO_INCREMENT PRIMARY KEY, IP VARCHAR(20), Log VARCHAR(1000), XML TEXT);
'@
$Q = 'BancaSellaStatusQuery.vb'; $F = 'BancaSellaPayFirst.vb'; $W = 'KeepStoreStalledPayments.vb'
$mutants = @(
    @{ Id = 'M01_ANNULLATO_PAGATO'; File = $Q; Old = 'Case "CAN", "STO", "REQ"'; New = 'Case "ZZZ"'; Kill = 'I04' },
    @{ Id = 'M02_INCASSO_NON_CONFRONTATO'; File = $Q; Old = ' OrElse collected <> authorized Then'; New = ' Then'; Kill = 'I05' },
    @{ Id = 'M03_RIFERIMENTO_NON_CONTROLLATO'; File = $Q; Old = ' OrElse Not String.Equals(values("ShopTransactionID"), reference, StringComparison.Ordinal) Then'; New = ' Then'; Kill = 'I02' },
    @{ Id = 'M05_TEMPO_TOTALE'; File = $Q; Old = 'If clock.ElapsedMilliseconds > timeout Then Return Failed("TEMPO")'; New = ''; Kill = 'H04' },
    @{ Id = 'M06_IMPORTO_NON_CONFRONTATO'; File = $F; Old = ' OrElse answer.Amount <> attempt.Amount Then Return Nothing'; New = ' Then Return Nothing'; Kill = 'G04' },
    @{ Id = 'M07_SEGNALATO_CREA_ORDINE'; File = $F; Old = 'attempt.CompanyId <> companyId OrElse attempt.Reason.Length > 0 OrElse'; New = 'attempt.CompanyId <> companyId OrElse'; Kill = 'G10' },
    @{ Id = 'M08_LIMITE_48_ORE'; File = $F; Old = 'AND DataAvvio >= DATE_SUB(NOW(), INTERVAL ?ore HOUR) "'; New = 'AND ?ore>0 "'; Kill = 'G11' },
    @{ Id = 'M09_RIFIUTO_SEGNALATO_CREA'; File = $F; Old = 'ReasonNotified, String.Empty))'; New = 'String.Empty, String.Empty))'; Kill = 'G14' },
    @{ Id = 'M10_STESSA_OPERAZIONE_DUE_INCASSI'; File = $F; Old = 'If attempt.BankReference.Length > 0 AndAlso'; New = 'If False AndAlso'; Kill = 'G03' },
    @{ Id = 'M11_NON_TROVATO_TACIUTO'; File = $W; Old = 'Then Return note.Round >= LastRound'; New = 'Then Return False'; Kill = 'G05' },
    @{ Id = 'M12_SENZA_FRENO'; File = $W; Old = 'If asked >= MaxQueries OrElse'; New = 'If False OrElse'; Kill = 'G18' },
    @{ Id = 'M14_NEGATO_SENZA_PAUSA'; File = $W; Old = ' Else Deny(companyId, card.ShopLogin, nowUtc)'; New = ''; Kill = 'G15' },
    @{ Id = 'M15_AVVISO_NON_PRENOTATO'; File = $W; Old = 'SetMark(connectionString, card, card.Mark, BancaSellaPayFirst.MarkReserved))'; New = 'True)'; Kill = 'G04' },
    @{ Id = 'M16_SOLO_IL_PRIMO_BLOCCO'; File = $W; Old = 'Loop While page.Count = MaxCards'; New = 'Loop While False'; Kill = 'G27' },
    @{ Id = 'M18_SEGNALATO_SOLO_RIFIUTI'; File = $F; Old = 'If(attempt.Reason = MarkReserved OrElse attempt.Reason = MarkNotified, ReasonNotified'; New = 'If(attempt.State = StateRefused AndAlso (attempt.Reason = MarkReserved OrElse attempt.Reason = MarkNotified), ReasonNotified'; Kill = 'G28' },
    @{ Id = 'M19_AVVISI_SOLO_PRIMO_BLOCCO'; File = $W; Old = 'Loop While block.Count = MaxCards'; New = 'Loop While False'; Kill = 'G29' },
    @{ Id = 'M20_DENARO_IN_CODA'; File = $W; Old = 'IsMoney(y.Answer).CompareTo(IsMoney(x.Answer))'; New = '0'; Kill = 'G29' },
    @{ Id = 'M17_RIFERIMENTO_VECCHIO_CHIESTO'; File = $W; Old = 'card.Unique AndAlso NoteOf'; New = 'NoteOf'; Kill = 'G26' }
)
if ($OnlyMutants) { $mutants = @($mutants | Where-Object { $_.Id.Substring(0, 3) -in $OnlyMutants.Split(',') }); if ($mutants.Count -eq 0) { throw 'nessuna mutazione scelta' } }
$failed = 0
try {
    $null = New-Item -ItemType Directory -Path $work
    $base = Start-Compile 'base' '' '' ''
    Start-PrivateMySql -Database $db
    $done = Invoke-PrivateSql $schema -Write
    if ($done -notmatch 'client exit=0') { throw ('schema: ' + $done) }
    $r = Invoke-Variant $base
    $r.Lines | ForEach-Object { Write-Host $_ }
    if ($r.Exit -ne 0) { $failed++ }
    if (-not $SkipMutations -and $failed -eq 0) {
        for ($k = 0; $k -lt $mutants.Count; $k += 4) {
            $group = @($mutants[$k..([Math]::Min($k + 3, $mutants.Count - 1))])
            $running = @(foreach ($m in $group) { Start-Compile $m.Id $m.File $m.Old $m.New })
            for ($j = 0; $j -lt $group.Count; $j++) {
                $x = Invoke-Variant $running[$j]
                $first = @($x.Lines | Where-Object { $_ -like 'FAIL *' } | Select-Object -First 1)
                if ($first.Count -eq 1 -and $first[0].StartsWith('FAIL ' + $group[$j].Kill)) { Write-Host ('PASS MUTATION ' + $group[$j].Id) }
                else { $failed++; Write-Host ('FAIL MUTATION ' + $group[$j].Id + ' ' + ($first -join '')) }
                Remove-Item -LiteralPath $running[$j].Dir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
} catch { $failed++; Write-Host ('FAIL ' + $_.Exception.Message) }
finally {
    $bad = Stop-PrivateMySql
    if ($bad) { $failed++; Write-Host ('FAIL ' + $bad) }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ('RESULT=' + $(if ($failed -eq 0) { 'PASS' } else { 'FAIL' }))
exit $(if ($failed -eq 0) { 0 } else { 1 })
