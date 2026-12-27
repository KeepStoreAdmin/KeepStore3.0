[CmdletBinding()]
param([switch]$SkipMutations)
# CONTACT-RECEIPT-1A: chi scrive da Contattaci riceve una conferma senza alcun suo testo, con un limite agli invii ripetuti.
# Compila le classi vere del sito con un trasporto finto (nessuna e-mail reale, nessun database) e controlla l'aggancio nella pagina. Solo ASCII nei controlli.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$temp = Join-Path ([IO.Path]::GetTempPath()) ('KeepStore-ContactReceipt-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
$vbc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$dlls = @('MailKit.dll', 'MimeKit.dll', 'BouncyCastle.Cryptography.dll', 'System.Formats.Asn1.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll',
          'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll', 'MySql.Data.dll')
$sources = @('TenantEmailTransportContracts', 'TenantEmailTransportProfileResolver', 'EmailCredentialStore', 'KeepStoreDpapiSecretDeposit', 'MailKitEmailTransport',
             'TenantEmailDeliveryService', 'KeepStoreTestIsolation', 'KeepStoreEmailTemplate') | ForEach-Object { Join-Path $repo ('App_Code\' + $_ + '.vb') }

function Read-Text([string]$path) { return [IO.File]::ReadAllText($path).Replace("`r`n", "`n") }
# Compila ed esegue il banco con il testo indicato della classe nuova: vero solo se tutto e verde.
function Test-Behaviour([string]$receiptText, [string]$name, [bool]$show) {
    $source = Join-Path $temp ($name + '.vb')
    $exe = Join-Path $temp ($name + '.exe')
    [IO.File]::WriteAllText($source, $receiptText, (New-Object Text.UTF8Encoding($true)))
    $refs = @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'System.Security.dll', 'System.Xml.dll') + ($dlls | ForEach-Object { Join-Path $repo ('Bin\' + $_) })
    $build = & $vbc (@('/nologo', '/target:exe', '/optionstrict-', ('/out:' + $exe), ('/reference:' + ($refs -join ','))) + $sources + $source + (Join-Path $repo 'Tools\ContactReceiptHarness.vb'))
    if ($LASTEXITCODE -ne 0) { throw ('CONTACT_RECEIPT_COMPILE ' + $name + ' ' + (($build | Where-Object { $_ -match 'error' } | Select-Object -First 3) -join ' | ')) }
    $output = @(& $exe)
    $code = $LASTEXITCODE
    if ($show) { $output | Write-Host }
    return ($code -eq 0 -and ($output -join "`n") -match 'CONTACT_RECEIPT_HARNESS checks=\d+ failures=0')
}
# La pagina: la conferma parte una volta sola, dopo l'esito positivo verso il negozio, e non puo cambiare cio che il cliente vede.
function Test-Page([string]$text) {
    $call = 'SendReceipt(tenant, fromEmailUser)'
    if ([regex]::Matches($text, [regex]::Escape($call)).Count -ne 1) { return $false }
    $deliver = $text.IndexOf('New TenantEmailDeliveryService().Deliver(deliveryRequest)')
    $failed = $text.IndexOf('deliveryResult.Status <> EmailTransportOperationStatus.Succeeded')
    $position = $text.IndexOf($call)
    $success = $text.IndexOf('ShowAlert("Messaggio inviato correttamente. Ti risponderemo il prima possibile.", False)')
    if ($deliver -lt 0 -or $failed -lt $deliver -or $position -lt $failed -or $success -lt $position) { return $false }
    if ($text.Substring($failed, $position - $failed) -notmatch '(?s)Return\s+End If') { return $false }
    return $text -match '(?s)Private Sub SendReceipt\(ByVal tenant As StorefrontSeoTenantIdentity, ByVal address As String\)\s+Try\s+KeepStoreContactReceipt\.Send\(tenant\.CompanyId, BuildContactBrand\(tenant, BuildSiteHomeUrl\(\), EmailLogoFileExists\(tenant\)\), address, Request\.UserHostAddress\)\s+Catch'
}

try {
    foreach ($d in $dlls) { Copy-Item -LiteralPath (Join-Path $repo ('Bin\' + $d)) -Destination $temp }
    $receiptPath = Join-Path $repo 'App_Code\KeepStoreContactReceipt.vb'
    if (-not (Test-Path -LiteralPath $receiptPath)) { throw 'CONTACT_RECEIPT_CLASS_MISSING' }
    $receipt = Read-Text $receiptPath
    $page = Read-Text (Join-Path $repo 'Contattaci.aspx.vb')
    if (-not (Test-Behaviour $receipt 'real' $true)) { throw 'C01_RECEIPT_BEHAVIOUR' }
    Write-Output 'PASS C01_RECEIPT_WITHOUT_VISITOR_TEXT_ONE_RECIPIENT_LIMITS_AND_SAFE_ERRORS'
    if (-not (Test-Page $page)) { throw 'C02_PAGE_GLUE' }
    Write-Output 'PASS C02_THE_PAGE_SENDS_THE_RECEIPT_ONCE_AFTER_THE_SHOP_MESSAGE'

    if (-not $SkipMutations) {
        $mutations = @(
            @('M1_ADDRESS_LIMIT', 'MaxPerAddressDay As Integer = 2', 'MaxPerAddressDay As Integer = 99'),
            @('M2_NORMALIZATION', '.Trim().ToLowerInvariant()', '.Trim()'),
            @('M3_WINDOW', 'AddressWindow As TimeSpan = TimeSpan.FromHours(24)', 'AddressWindow As TimeSpan = TimeSpan.FromHours(12)'),
            @('M4_COMPANY_KEY', '"C|" & companyId.ToString(CultureInfo.InvariantCulture)', '"C|"'),
            @('M5_DISPLAY_NAME_IS_THE_ADDRESS', '.DisplayName = String.Empty', '.DisplayName = address')
        )
        foreach ($m in $mutations) {
            if ([regex]::Matches($receipt, [regex]::Escape($m[1])).Count -ne 1) { throw ('MUTATION_NOT_APPLICABLE ' + $m[0]) }
            if (Test-Behaviour $receipt.Replace($m[1], $m[2]) $m[0] $false) { throw ('MUTATION_SURVIVED ' + $m[0]) }
            Write-Output ('PASS MUTATION_DETECTED ' + $m[0])
        }
        $early = $page.Replace('            SendReceipt(tenant, fromEmailUser)' + "`n", '').Replace('            Dim deliveryResult As EmailDeliveryResult', '            SendReceipt(tenant, fromEmailUser)' + "`n" + '            Dim deliveryResult As EmailDeliveryResult')
        if ($early -ceq $page -or (Test-Page $early)) { throw 'MUTATION_SURVIVED M6_RECEIPT_BEFORE_THE_RESULT' }
        Write-Output 'PASS MUTATION_DETECTED M6_RECEIPT_BEFORE_THE_RESULT'
    }
    Write-Output 'CONTACT_RECEIPT_PASS'
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
