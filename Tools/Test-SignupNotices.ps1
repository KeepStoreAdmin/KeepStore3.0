[CmdletBinding()]
param([switch]$SkipMutations)
# SITE-SIGNUP-NOTICES-1A: avviso al negozio per le iscrizioni e avvisi di sicurezza al cliente.
# Classi vere del sito con trasporto finto: nessuna e-mail. Script veri di docs/AVVISI_ISCRIZIONE_DB_SCRIPTS.md su un MySQL privato e temporaneo. L'avviso al cliente approvato si prova sul LAB con Tools/Test-AccessInvite.ps1.
# Solo ASCII (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$temp = Join-Path ([IO.Path]::GetTempPath()) ('KeepStore-SignupNotices-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
$vbc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$dlls = @('MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll',
          'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll', 'MySql.Data.dll')
$classes = @('KeepStoreSignupNotice', 'KeepStoreAccountSecurityNotice', 'TenantEmailDeliveryService')
$fixed = @('TenantEmailTransportContracts', 'TenantEmailTransportProfileResolver', 'EmailCredentialStore', 'KeepStoreDpapiSecretDeposit', 'MailKitEmailTransport',
           'KeepStoreTestIsolation', 'KeepStoreEmailTemplate') | ForEach-Object { Join-Path $repo ('App_Code\' + $_ + '.vb') }
# Il tipo di cliente sta in KeepStoreSalesMode, l'identita del sito vero si legge dal database: qui basta la forma.
$stub = 'Public Enum RegistrationCustomerType
None = 0
PrivateCustomer = 1
Company = 2
PublicBody = 3
End Enum
Public Class StorefrontSeoTenantIdentity
Public Property CompanyId As Integer
Public Property CompanyName As String
Public Property SupportEmail As String
Public Property SupportPhone As String
Public Property CanonicalBaseUrl As String
Public Property LogoFileName As String
End Class
Public Class StorefrontSeoTenantContext
Public Shared Function Resolve(ByVal context As System.Web.HttpContext) As StorefrontSeoTenantIdentity
Return Nothing
End Function
End Class'

function Read-Text([string]$path) { return [IO.File]::ReadAllText((Join-Path $repo $path)).Replace("`r`n", "`n") }
function Test-Behaviour([hashtable]$texts, [string]$name, [bool]$show) {
    $exe = Join-Path $temp ($name + '.exe')
    $sources = @($fixed)
    foreach ($k in $texts.Keys) { $f = Join-Path $temp ($name + '-' + $k + '.vb'); [IO.File]::WriteAllText($f, $texts[$k], (New-Object Text.UTF8Encoding($true))); $sources += $f }
    $refs = @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'System.Xml.dll') + ($dlls | ForEach-Object { Join-Path $repo ('Bin\' + $_) })
    $build = & $vbc (@('/nologo', '/target:exe', '/optionstrict-', '/imports:Microsoft.VisualBasic', ('/out:' + $exe), ('/reference:' + ($refs -join ','))) + $sources + (Join-Path $repo 'Tools\SignupNoticesHarness.vb'))
    if ($LASTEXITCODE -ne 0) { throw ('SIGNUP_NOTICES_COMPILE ' + $name + ' ' + (($build | Where-Object { $_ -match 'error' } | Select-Object -First 3) -join ' | ')) }
    $output = @(& $exe); $code = $LASTEXITCODE
    if ($show) { $output | Write-Host }
    return ($code -eq 0 -and ($output -join "`n") -match 'SIGNUP_NOTICES_HARNESS checks=\d+ failures=0')
}
# Le pagine: ordine e indirizzo sono la sostanza, si guardano nel testo.
function Test-Pages([hashtable]$p) {
    $r = $p['registrazione']
    $release = $r.IndexOf("            ReleaseRegistrationLock()`n            If Not added Then")
    $notice = $r.IndexOf('shopNoticeSent = KeepStoreSignupNotice.Send(HttpContext.Current, registeredCompanyId, BuildSignupInfo())')
    $confirm = $r.IndexOf('Email("Conferma registrazione al sito ", 1)')
    if ($release -lt 0 -or $notice -lt $release -or $confirm -lt $notice) { return 'P01 ordine della registrazione' }
    if (-not $r.Contains('.SkipAdministrativeCopy = (tipo = 1 AndAlso shopNoticeSent),')) { return 'P02 copia nascosta tolta senza avviso partito' }
    if (-not $r.Contains('info.CustomerType = SelectedCustomerType()')) { return 'P03 tipo di cliente' }
    foreach ($k in @('password', 'reset')) {
        $t = $p[$k]
        $read = $t.IndexOf('KeepStoreAccountSecurityNotice.ReadRecipient(conn, tx, ')
        $commit = $t.IndexOf('tx.Commit()', [Math]::Max($read, 0))
        if ($read -lt 0 -or $commit -lt $read -or [regex]::Matches($t, 'KeepStoreAccountSecurityNotice\.Send\(HttpContext\.Current, account, KeepStoreAccountSecurityNotice\.PasswordChange\)').Count -ne 1) { return ('P04 avviso password ' + $k) }
    }
    if ($p['reset'].IndexOf('KeepStoreAccountSecurityNotice.Send(') -lt $p['reset'].IndexOf('KeepStoreAccountSecurityNotice.ReadRecipient(')) { return 'P05 avviso prima del commit' }
    $e = $p['edit']
    if (-not $e.Contains('.Address = current.Email}') -or $e.IndexOf('KeepStoreAccountSecurityNotice.Send(') -lt $e.IndexOf('tr.Commit()') -or
        -not $e.Contains('If emailChanged Then KeepStoreAccountSecurityNotice.Send(HttpContext.Current, oldAddress, KeepStoreAccountSecurityNotice.EmailChange)')) { return 'P06 avviso al vecchio indirizzo' }
    return ''
}

try {
    foreach ($d in $dlls) { Copy-Item -LiteralPath (Join-Path $repo ('Bin\' + $d)) -Destination $temp }
    $texts = @{ 'stub' = $stub }
    foreach ($c in $classes) {
        if (-not (Test-Path -LiteralPath (Join-Path $repo ('App_Code\' + $c + '.vb')))) { throw ('SIGNUP_NOTICES_CLASS_MISSING ' + $c) }
        $texts[$c] = Read-Text ('App_Code\' + $c + '.vb')
    }
    $pages = @{ 'registrazione' = (Read-Text 'registrazione.aspx.vb'); 'password' = (Read-Text 'password.aspx.vb'); 'reset' = (Read-Text 'App_Code\PasswordResetTokenService.vb'); 'edit' = (Read-Text 'my-account-edit.aspx.vb') }
    if (-not (Test-Behaviour $texts 'real' $true)) { throw 'N01_BEHAVIOUR' }
    $page = Test-Pages $pages
    if ($page -ne '') { throw ('N02_PAGES ' + $page) }
    Write-Output 'PASS N01_BEHAVIOUR N02_PAGES'

    $doc = Read-Text 'docs\AVVISI_ISCRIZIONE_DB_SCRIPTS.md'
    function Invoke-Script([string]$k, [string]$account = 'ks_prova') {
        $sql = [regex]::Match($doc, '(?s)## 20261228_SITE_SIGNUP_NOTICES_1A_' + $k + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value
        if ($sql -eq '') { throw ('SCRIPT_MISSING ' + $k) }
        return (Invoke-PrivateSql ($sql.Replace("@ks_account_atteso = 'ks_taikun'", "@ks_account_atteso = '$account'")) -Write)
    }
    function Check([bool]$ok, [string]$name) { if (-not $ok) { throw $name } }
    function Invoke-Database([string]$mode) {
        $binding = '<runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">'
        foreach ($d in Get-ChildItem -LiteralPath $temp -Filter 'System.*.dll') {
            $n = [Reflection.AssemblyName]::GetAssemblyName($d.FullName)
            $binding += '<dependentAssembly><assemblyIdentity name="' + $n.Name + '" publicKeyToken="' + (-join ($n.GetPublicKeyToken() | ForEach-Object { $_.ToString('x2') })) + '" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-' + $n.Version + '" newVersion="' + $n.Version + '"/></dependentAssembly>'
        }
        [IO.File]::WriteAllText((Join-Path $temp 'real.exe.config'), '<?xml version="1.0"?><configuration>' + $binding + '</assemblyBinding></runtime></configuration>')
        $o = @(& (Join-Path $temp 'real.exe') $mode ('Server=.;Protocol=pipe;Pipe Name=' + $script:PmPipe + ';Uid=ks_prova;Database=taikun;SslMode=Disabled;AllowPublicKeyRetrieval=true'))
        if ($LASTEXITCODE -ne 0) { throw ('N03_DATABASE ' + $mode + ' ' + ($o -join ' ')) }
    }
    . (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
    try {
        Start-PrivateMySql 'taikun'
        $null = Invoke-PrivateSql ("CREATE TABLE aziende_ecommerce (id int NOT NULL AUTO_INCREMENT PRIMARY KEY, AziendeId int NOT NULL, EcommerceAbilitato tinyint(1) NOT NULL DEFAULT 0, UNIQUE KEY UX (AziendeId)) ENGINE=InnoDB;" +
            "INSERT INTO aziende_ecommerce (AziendeId, EcommerceAbilitato) VALUES (1, 1), (2, 1); CREATE TABLE utenti (Id int PRIMARY KEY, AziendeId int); CREATE TABLE login (id int PRIMARY KEY, UtentiId int, email varchar(50));" +
            "INSERT INTO utenti VALUES (10, 7); INSERT INTO login VALUES (100, 10, 'mario@cliente.example.it'), (101, 10, NULL);") -Write
        Invoke-Database 'vecchio'
        foreach ($k in 'preflight', 'forward', 'verify', 'rollback') { Check ((Invoke-Script $k 'ks_taikun') -match 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI') ('S1 ' + $k + ' non si ferma con un altro account') }
        Check ((Invoke-Script 'preflight') -match 'AVVISI_PREFLIGHT_OK') 'S2 preflight'
        Check ((Invoke-Script 'verify') -match 'AVVISI_VERIFY_DA_VERIFICARE') 'S3 verify prima del forward'
        $null = Invoke-PrivateSql 'ALTER TABLE aziende_ecommerce ADD COLUMN AvvisoApprovazione varchar(3);' -Write
        Check ((Invoke-Script 'preflight') -match 'AVVISI_PREFLIGHT_DA_VERIFICARE' -and (Invoke-Script 'forward') -match 'KEEPSTORE_STOP_TABELLA_NON_PREVISTA') 'S4 colonna diversa'
        $null = Invoke-PrivateSql 'ALTER TABLE aziende_ecommerce DROP COLUMN AvvisoApprovazione, ADD COLUMN AvvisoIscrizione tinyint NOT NULL DEFAULT 0;' -Write
        Check ((Invoke-Script 'forward') -match 'AVVISI_FORWARD_OK') 'S5 forward da uno stato a meta'
        Check ((Invoke-Script 'forward') -match '(?s)NIENTE_DA_FARE.*AVVISI_FORWARD_OK') 'S6 forward ripetuto'
        Check ((Invoke-Script 'verify') -match 'AVVISI_VERIFY_OK') 'S7 verify'
        $null = Invoke-PrivateSql "UPDATE aziende_ecommerce SET AvvisoIscrizione = 2, AvvisoIscrizioneEmail = 'vendite@alfa.example.it' WHERE AziendeId = 1;" -Write
        Invoke-Database 'nuovo'
        Check ((Invoke-Script 'rollback') -match 'KEEPSTORE_STOP_SCELTE_PRESENTI') 'S8 rollback fermo con le scelte'
        # S10: il conteggio delle scelte fallisce e il client prosegue dopo l'errore (come SQLyog senza «Halt on error»): le colonne e le scelte restano.
        $broken = ([regex]::Match($doc, '(?s)## 20261228_SITE_SIGNUP_NOTICES_1A_rollback\.sql\n\n```sql\n(.*?)```').Groups[1].Value).Replace("@ks_account_atteso = 'ks_taikun'", "@ks_account_atteso = 'ks_prova'")
        Check ([regex]::Matches($broken, 'FROM aziende_ecommerce WHERE AvvisoIscrizione <> 0').Count -eq 1) 'S10 punto del conteggio trovato'
        $forced = New-PrivateSqlClient; $forced.Arguments = $forced.Arguments.Replace(' --batch ', ' --batch --force ')
        $fp = [Diagnostics.Process]::Start($forced); $fo = $fp.StandardOutput.ReadToEndAsync(); $fe = $fp.StandardError.ReadToEndAsync()
        $fb = (New-Object Text.UTF8Encoding($false)).GetBytes($broken.Replace('FROM aziende_ecommerce WHERE AvvisoIscrizione <> 0', 'FROM aziende_ecommerce_manca WHERE AvvisoIscrizione <> 0'))
        $fp.StandardInput.BaseStream.Write($fb, 0, $fb.Length); $fp.StandardInput.Close(); $null = $fp.WaitForExit(120000); $forcedText = $fo.Result + "`n" + $fe.Result; $fp.Dispose()
        Check ($forcedText -match 'aziende_ecommerce_manca' -and $forcedText -match 'AVVISI_ROLLBACK') 'S10 conteggio fallito e script proseguito fino in fondo'
        Check ($forcedText -match 'KEEPSTORE_STOP_SCELTE_PRESENTI') 'S10 conteggio fallito: lo script si ferma da solo'
        Check ((Invoke-PrivateSql "SELECT CONCAT('colonne=', (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME LIKE 'Avviso%'), ' scelta=', (SELECT AvvisoIscrizione FROM aziende_ecommerce WHERE AziendeId = 1));") -match 'colonne=3 scelta=2') 'S10 colonne e scelte intatte'
        $null = Invoke-PrivateSql "UPDATE aziende_ecommerce SET AvvisoIscrizione = 0, AvvisoIscrizioneEmail = NULL;" -Write
        Check ((Invoke-Script 'rollback') -match 'AVVISI_ROLLBACK_OK' -and (Invoke-Script 'rollback') -match 'AVVISI_ROLLBACK_OK') 'S9 rollback'
    } finally { $end = Stop-PrivateMySql; if ($end -ne '') { Write-Warning ('MySQL privato: ' + $end) } }
    Write-Output 'PASS N03_DATABASE_AND_SCRIPTS'
    if (-not $SkipMutations) {
        $mutations = @(
            @('M1_COPY_ALWAYS_REMOVED', 'TenantEmailDeliveryService', ' AndAlso Not request.SkipAdministrativeCopy', ' AndAlso False'),
            @('M2_VAT_INSTEAD_OF_TYPE', 'KeepStoreSignupNotice', 'Case 2 : Return info.CustomerType = RegistrationCustomerType.Company OrElse info.CustomerType = RegistrationCustomerType.PublicBody', 'Case 2 : Return info.VatNumber <> ""'),
            @('M3_FAILURE_COUNTS_AS_SENT', 'KeepStoreSignupNotice', 'If result IsNot Nothing AndAlso result.Status = EmailTransportOperationStatus.Succeeded Then Return True', 'Return True'),
            @('M4_NO_LIMIT', 'KeepStoreSignupNotice', 'If times.Count >= MaxPerCompanyHour Then Return False', ''),
            @('M5_INVISIBLE_CHARACTERS', 'KeepStoreSignupNotice', 'If category = UnicodeCategory.Format Then Continue For', ''),
            @('M6_ANY_COMPANY', 'KeepStoreAccountSecurityNotice', 'OrElse account.CompanyId <> companyId ', ''),
            @('M7_EVERY_EMPTY_RECIPIENT', 'TenantEmailDeliveryService', 'If message.To.Count = 0 AndAlso Not primaryRecipientFromProfileReplyTo Then', 'If False Then')
        )
        foreach ($m in $mutations) {
            if ([regex]::Matches($texts[$m[1]], [regex]::Escape($m[2])).Count -ne 1) { throw ('MUTATION_NOT_APPLICABLE ' + $m[0]) }
            $copy = $texts.Clone(); $copy[$m[1]] = $texts[$m[1]].Replace($m[2], $m[3])
            if (Test-Behaviour $copy $m[0] $false) { throw ('MUTATION_SURVIVED ' + $m[0]) }
            Write-Output ('PASS MUTATION_DETECTED ' + $m[0])
        }
        $pageMutations = @(
            @('M8_COPY_REMOVED_WITHOUT_NOTICE', 'registrazione', '(tipo = 1 AndAlso shopNoticeSent)', '(tipo = 1)'),
            @('M9_NEW_ADDRESS', 'edit', '.Address = current.Email}', '.Address = updated.Email}')
        )
        foreach ($m in $pageMutations) {
            $copy = $pages.Clone(); $copy[$m[1]] = $pages[$m[1]].Replace($m[2], $m[3])
            if ($copy[$m[1]] -ceq $pages[$m[1]] -or (Test-Pages $copy) -eq '') { throw ('MUTATION_SURVIVED ' + $m[0]) }
            Write-Output ('PASS MUTATION_DETECTED ' + $m[0])
        }
    }
    Write-Output 'SIGNUP_NOTICES_PASS'
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
