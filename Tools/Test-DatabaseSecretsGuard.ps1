[CmdletBinding()]
param(
    [string]$RepositoryRoot,
    [string]$BaseRef = 'origin/frontend-rebuild',
    [string]$CandidateManifestPath,
    [string]$ArtifactRoot,
    [switch]$SelfTest,
    [switch]$GitCandidateSelfTest,
    [string]$TestRoot
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }

function Test-SyntheticValue([string]$Value) {
    return $Value -cmatch '^(?:KS-DBCFG-(?:FIXTURE|TEST)-[A-Za-z0-9_.:-]+|SYNTHETIC[_-][A-Za-z0-9_.:-]+|FAKE[_-][A-Za-z0-9_.:-]+|fixture-[A-Za-z0-9_.:-]+)$'
}

# REPO-CLEANUP-VS-VETRINA-1A: lines of a unified diff from raw bytes. Only added lines ('+') must be strict UTF-8 (they are the content
# being checked); removed lines and hunk headers can carry old Latin-1 text and are kept lossless (ISO-8859-1), never rejected.
function ConvertFrom-GuardPatchBytes([byte[]]$Bytes) {
    $strict=New-Object Text.UTF8Encoding($false, $true)
    $lossless=[Text.Encoding]::GetEncoding(28591)
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $start=0
    while($start -lt $Bytes.Length){
        $end=[Array]::IndexOf($Bytes,[byte]10,$start)
        if($end -lt 0){$end=$Bytes.Length}
        $length=$end-$start
        if($length -gt 0 -and $Bytes[$end-1] -eq 13){$length--}
        if($length -gt 0){
            if($Bytes[$start] -eq 43){
                try{$lines.Add($strict.GetString($Bytes,$start,$length))}catch{throw 'SECRETS_GUARD_GIT_FAILED'}
            }else{$lines.Add($lossless.GetString($Bytes,$start,$length))}
        }
        $start=$end+1
    }
    return $lines.ToArray()
}

# GUARD-QUOTED-PATHS-1A: nome del file dall'intestazione '+++ ' di git. Con core.quotePath=true un nome con byte non ASCII, virgolette,
# backslash o caratteri di controllo arriva tra virgolette con gli escape del C e gli ottali come byte (poi UTF-8 stretto); git aggiunge un
# TAB finale ai nomi con spazio. '/dev/null' = nessun file di destinazione (''). Qualunque altra forma: fail chiuso.
function ConvertFrom-GuardGitPath([string]$Raw) {
    if($Raw -ceq '/dev/null'){return ''}
    $name=$null
    if($Raw.StartsWith('"')){
        $bytes=New-Object 'System.Collections.Generic.List[byte]'
        $index=1
        $closed=$false
        while($index -lt $Raw.Length){
            $char=$Raw[$index]
            if($char -eq [char]34){$closed=$true;$index++;break}
            if([int]$char -lt 32 -or [int]$char -gt 126){throw 'SECRETS_GUARD_GIT_FAILED'}
            if($char -ne [char]92){$bytes.Add([byte][int]$char);$index++;continue}
            if($index+1 -ge $Raw.Length){throw 'SECRETS_GUARD_GIT_FAILED'}
            $next=$Raw[$index+1]
            if($index+3 -lt $Raw.Length -and $Raw.Substring($index+1,3) -match '^[0-3][0-7]{2}$'){
                $bytes.Add([Convert]::ToByte($Raw.Substring($index+1,3),8));$index+=4;continue
            }
            $value=switch -CaseSensitive ([string]$next){'a'{7}'b'{8}'t'{9}'n'{10}'v'{11}'f'{12}'r'{13}'"'{34}'\'{92}default{-1}}
            if($value -lt 0){throw 'SECRETS_GUARD_GIT_FAILED'}
            $bytes.Add([byte]$value);$index+=2
        }
        $rest=$Raw.Substring($index)
        if(-not $closed -or ($rest -cne '' -and $rest -cne "`t")){throw 'SECRETS_GUARD_GIT_FAILED'}
        try{$name=(New-Object Text.UTF8Encoding($false, $true)).GetString($bytes.ToArray())}catch{throw 'SECRETS_GUARD_GIT_FAILED'}
    }else{
        $name=if($Raw.EndsWith("`t")){$Raw.Substring(0,$Raw.Length-1)}else{$Raw}
        foreach($char in $name.ToCharArray()){if([int]$char -lt 32 -or [int]$char -gt 126){throw 'SECRETS_GUARD_GIT_FAILED'}}
    }
    if(-not $name.StartsWith('b/') -or $name.Length -le 2){throw 'SECRETS_GUARD_GIT_FAILED'}
    return $name.Substring(2)
}

# GUARD-QUOTED-PATHS-1A: lettore a stati del diff (--unified=0). Un'intestazione vale solo fra 'diff --git' e il primo '@@'; dopo
# '@@ -a[,b] +c[,d] @@' si consumano esattamente b righe '-' e d righe '+' (eventuale contesto ' ' scala entrambe, '\ No newline' non conta).
# Conteggi non esauriti al file seguente o alla fine, riga inattesa, riga aggiunta senza file: fail chiuso. Mai piu una riga di contenuto
# presa per intestazione (prima '++ x' nel file spegneva il controllo del resto, '++ b/altro.ps1' spostava il contenuto su un altro file).
function Read-GuardPatch([string[]]$Lines) {
    $texts=New-Object 'System.Collections.Generic.Dictionary[string,System.Text.StringBuilder]' ([StringComparer]::Ordinal)
    $counts=New-Object 'System.Collections.Generic.Dictionary[string,int]' ([StringComparer]::Ordinal)
    $state='start'
    $path=$null
    $old=0
    $new=0
    foreach($line in $Lines){
        if($state -ceq 'hunk'){
            $first=if($line.Length -gt 0){$line[0]}else{[char]0}
            if($first -eq [char]43){
                if($new -le 0 -or [string]::IsNullOrEmpty($path)){throw 'SECRETS_GUARD_GIT_FAILED'}
                $new--
                if(-not $texts.ContainsKey($path)){$texts[$path]=New-Object Text.StringBuilder;$counts[$path]=0}
                [void]$texts[$path].AppendLine($line.Substring(1))
                $counts[$path]++
            }elseif($first -eq [char]45){
                if($old -le 0){throw 'SECRETS_GUARD_GIT_FAILED'}
                $old--
            }elseif($first -eq [char]32){
                if($old -le 0 -or $new -le 0){throw 'SECRETS_GUARD_GIT_FAILED'}
                $old--;$new--
            }elseif($first -ne [char]92){throw 'SECRETS_GUARD_GIT_FAILED'}
            if($old -eq 0 -and $new -eq 0){$state='after'}
            continue
        }
        if($line.StartsWith('diff --git ')){$state='header';$path=$null;continue}
        if($state -ceq 'start'){throw 'SECRETS_GUARD_GIT_FAILED'}
        if($line.StartsWith('@@ ')){
            $hunk=[regex]::Match($line,'^@@ -[0-9]+(?:,([0-9]+))? \+[0-9]+(?:,([0-9]+))? @@')
            if(-not $hunk.Success -or $null -eq $path){throw 'SECRETS_GUARD_GIT_FAILED'}
            $old=if($hunk.Groups[1].Success){[int]$hunk.Groups[1].Value}else{1}
            $new=if($hunk.Groups[2].Success){[int]$hunk.Groups[2].Value}else{1}
            if($old+$new -eq 0){throw 'SECRETS_GUARD_GIT_FAILED'}
            $state='hunk'
            continue
        }
        if($state -ceq 'after'){
            if($line.StartsWith('\')){continue}
            throw 'SECRETS_GUARD_GIT_FAILED'
        }
        if($line.StartsWith('+++ ')){
            if($null -ne $path){throw 'SECRETS_GUARD_GIT_FAILED'}
            $path=ConvertFrom-GuardGitPath $line.Substring(4)
            continue
        }
        if($line.StartsWith('+') -or $line.StartsWith(' ') -or $line.StartsWith('\')){throw 'SECRETS_GUARD_GIT_FAILED'}
    }
    if($state -ceq 'hunk'){throw 'SECRETS_GUARD_GIT_FAILED'}
    return [pscustomobject]@{Texts=$texts;Counts=$counts}
}

# GUARD-QUOTED-PATHS-1A: tipi binari ammessi senza controllo del contenuto (git non mostra le righe di un binario). Un file trattato come
# binario con un'altra estensione (per esempio un .txt con '-diff' in .gitattributes o con un byte NUL) e rifiutato.
$script:GuardBinaryExtensions=@('png','jpg','jpeg','gif','webp','bmp','ico','tif','tiff','psd','avif','svgz','otf','ttf','woff','woff2','eot',
    'pdf','doc','docx','xls','xlsx','ppt','pptx','odt','ods','odp','zip','rar','7z','gz','tgz','mp3','mp4','wav','ogg','webm','avi','mov','swf',
    'dll','exe','msi','pdb','refresh')

function Invoke-GuardGit([string]$Root, [string[]]$Arguments, [switch]$RawOutput, [switch]$PatchLines) {
    $process=$null
    try {
        $info=New-Object Diagnostics.ProcessStartInfo
        $info.FileName=@(Get-Command git.exe -CommandType Application -ErrorAction Stop)[0].Source
        $info.WorkingDirectory=$Root
        $info.UseShellExecute=$false
        $info.CreateNoWindow=$true
        $info.RedirectStandardOutput=$true
        $info.RedirectStandardError=$true
        $info.EnvironmentVariables['GIT_OPTIONAL_LOCKS']='0'
        $quoted=@($Arguments|ForEach-Object {
            $argument=[regex]::Replace([string]$_,'(\\*)"','$1$1\"')
            $argument=[regex]::Replace($argument,'(\\+)$','$1$1')
            '"'+$argument+'"'
        })
        $info.Arguments=$quoted -join ' '
        $process=New-Object Diagnostics.Process
        $process.StartInfo=$info
        [void]$process.Start()
        # REPO-CLEANUP-VS-VETRINA-1A: both pipes are always drained as bytes and decoded only after git has exited. A decoding error
        # inside the reader used to stop draining the pipe and left git (and the guard) blocked for ever. Any stall: kill, fail closed.
        $outBuffer=New-Object IO.MemoryStream
        $errBuffer=New-Object IO.MemoryStream
        $stdout=$process.StandardOutput.BaseStream.CopyToAsync($outBuffer)
        $stderr=$process.StandardError.BaseStream.CopyToAsync($errBuffer)
        if(-not $process.WaitForExit(600000)){
            try{$process.Kill()}catch{}
            throw 'SECRETS_GUARD_GIT_FAILED'
        }
        try{$drained=[Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($stdout,$stderr),60000)}catch{throw 'SECRETS_GUARD_GIT_FAILED'}
        if(-not $drained){throw 'SECRETS_GUARD_GIT_FAILED'}
        if($process.ExitCode -ne 0){throw 'SECRETS_GUARD_GIT_FAILED'}
        # Git's CRLF warnings are not content or failures. Do not forward them.
        $bytes=$outBuffer.ToArray()
        if($PatchLines){return @(ConvertFrom-GuardPatchBytes $bytes)}
        try{$text=(New-Object Text.UTF8Encoding($false, $true)).GetString($bytes)}catch{throw 'SECRETS_GUARD_GIT_FAILED'}
        if($RawOutput){return $text}
        return @($text -split '\r?\n'|Where-Object {$_ -ne ''})
    } finally {if($null -ne $process){$process.Dispose()}}
}

function Get-GuardPrivateIntroductions([string]$Root, [string]$Reference) {
    # --cached is independent of unstaged edits/deletions. --no-renames makes
    # copy/rename destinations additions, without examining blob similarity.
    $raw=[string](Invoke-GuardGit $Root @('diff','--cached','--name-status','-z','--no-renames',$Reference,'--') -RawOutput)
    if($raw.Length -eq 0){return}
    $fields=$raw.Split([char]0)
    if($fields[$fields.Length-1] -cne '' -or $fields.Length % 2 -ne 1){throw 'SECRETS_GUARD_METADATA_INVALID'}
    for($index=0;$index -lt $fields.Length-1;$index+=2){
        $status=$fields[$index]
        $path=$fields[$index+1]
        if($status -cnotmatch '^[AMDT]$' -or [string]::IsNullOrEmpty($path)){throw 'SECRETS_GUARD_METADATA_INVALID'}
        if($status -ceq 'A' -and (Test-PrivatePublicationPath $path -AllowApprovedSourceMigration)){$path}
    }
}

function Test-PrivatePublicationPath([string]$Path, [switch]$AllowApprovedSourceMigration) {
    $normalized = $Path.Replace('\','/')
    # PO-authorized source-only exception for sixteen named migration files (four four-file sets:
    # ORDER_VAT_ID_SEMANTICS_P1_1A, ORDER_DOCUMENT_NUMBER_OUT_P0B_1A, ORDER_ROUNDING_HALF_UP_1A and ORDER_TOTALS_DB_SOURCE_1A, the last three
    # under the PO's 2026-11-12 "Database autorevole" rule: numbering, rounding and totals fixes are delivered as database migrations).
    # ORDER_CHAIN_UNIVERSAL_1A (one standard chain for any database at the pre-P1 level) is approved the same way, four files by name.
    # The two read-only routine scripts in Database Taikun/Diagnostics (ROUTINE_DIAGNOSTIC_READONLY_1A, ROUTINE_EXPORT_READONLY_1A) are approved the same way:
    # standard text, no write statement, no customer data, run by the operator on the selected database.
    # This never exempts content scanning or publication artifacts/dumps.
    $approvedVatMigrations = @(
        'Database Taikun/Migrations/20261027_ORDER_VAT_ID_SEMANTICS_P1_1A_preflight.sql',
        'Database Taikun/Migrations/20261027_ORDER_VAT_ID_SEMANTICS_P1_1A_forward.sql',
        'Database Taikun/Migrations/20261027_ORDER_VAT_ID_SEMANTICS_P1_1A_verify.sql',
        'Database Taikun/Migrations/20261027_ORDER_VAT_ID_SEMANTICS_P1_1A_rollback.sql',
        'Database Taikun/Migrations/20261112_ORDER_DOCUMENT_NUMBER_OUT_P0B_1A_preflight.sql',
        'Database Taikun/Migrations/20261112_ORDER_DOCUMENT_NUMBER_OUT_P0B_1A_forward.sql',
        'Database Taikun/Migrations/20261112_ORDER_DOCUMENT_NUMBER_OUT_P0B_1A_verify.sql',
        'Database Taikun/Migrations/20261112_ORDER_DOCUMENT_NUMBER_OUT_P0B_1A_rollback.sql',
        'Database Taikun/Migrations/20261112_ORDER_ROUNDING_HALF_UP_1A_preflight.sql',
        'Database Taikun/Migrations/20261112_ORDER_ROUNDING_HALF_UP_1A_forward.sql',
        'Database Taikun/Migrations/20261112_ORDER_ROUNDING_HALF_UP_1A_verify.sql',
        'Database Taikun/Migrations/20261112_ORDER_ROUNDING_HALF_UP_1A_rollback.sql',
        'Database Taikun/Migrations/20261112_ORDER_TOTALS_DB_SOURCE_1A_preflight.sql',
        'Database Taikun/Migrations/20261112_ORDER_TOTALS_DB_SOURCE_1A_forward.sql',
        'Database Taikun/Migrations/20261112_ORDER_TOTALS_DB_SOURCE_1A_verify.sql',
        'Database Taikun/Migrations/20261112_ORDER_TOTALS_DB_SOURCE_1A_rollback.sql',
        'Database Taikun/Diagnostics/20261113_ROUTINE_DIAGNOSTIC_READONLY_1A.sql',
        'Database Taikun/Diagnostics/20261113_ROUTINE_EXPORT_READONLY_1A.sql',
        'Database Taikun/Migrations/20261113_ORDER_CHAIN_UNIVERSAL_1A_preflight.sql',
        'Database Taikun/Migrations/20261113_ORDER_CHAIN_UNIVERSAL_1A_forward.sql',
        'Database Taikun/Migrations/20261113_ORDER_CHAIN_UNIVERSAL_1A_verify.sql',
        'Database Taikun/Migrations/20261113_ORDER_CHAIN_UNIVERSAL_1A_rollback.sql'
    )
    if ($AllowApprovedSourceMigration -and $normalized -cin $approvedVatMigrations) { return $false }
    # SITE-STATIC-ASSETS-CACHE-1A (eccezione autorizzata dal PO il 17/12/2026): i due web.config di cartella con la sola cache del browser.
    # Non sono privati per percorso esatto (maiuscole comprese); il loro testo INTERO deve passare Test-ApprovedCacheConfigText ovunque
    # il guard li incontra (copia di lavoro e artefatto). Ogni altro web.config, a qualunque livello, resta privato.
    if ($normalized -cin (Get-ApprovedCacheConfigPaths)) { return $false }
    return $normalized -match '(?i)(?:^|/)(?:web(?:\.[^/]+)?\.config|machinekey\.config|connectionstrings\.config|appsettings\.config|\.env(?:\.[^/]+)?|[^/]+\.(?:pfx|p12|key|dpapi|bak|backup|sql|log))$' -or
        $normalized -match '(?i)(?:^|/)(?:App_Data|backups|EmailCredentials)(?:/|$)'
}

function Get-ApprovedCacheConfigPaths {
    return @('Public/assets/keepstore/web.config', 'Public/assets/images/web.config')
}

# Vero solo per: dichiarazione XML facoltativa, commenti senza < ne >, spazi e configuration/system.webServer/staticContent/clientCache
# (senza attributi sui primi tre; su clientCache solo cacheControlMode="UseMaxAge" e cacheControlMaxAge d.hh:mm:ss). Lettore senza DTD.
function Test-ApprovedCacheConfigText([string]$Text) {
    if ([string]::IsNullOrEmpty($Text)) { return $false }
    if ($Text -match '(?i)<!DOCTYPE|<!ENTITY|<!\[CDATA\[|&') { return $false }
    $settings = New-Object System.Xml.XmlReaderSettings
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $settings.IgnoreWhitespace = $false
    $expected = @('configuration', 'system.webServer', 'staticContent', 'clientCache')
    $seen = 0; $declaration = $false; $ended = 0
    $reader = $null
    try {
        $reader = [System.Xml.XmlReader]::Create((New-Object System.IO.StringReader($Text)), $settings)
        while ($reader.Read()) {
            switch ($reader.NodeType) {
                'XmlDeclaration' { if ($declaration -or $seen -gt 0) { return $false }; $declaration = $true }
                'Whitespace' { }
                'Comment' { if ($reader.Value -match '[<>]') { return $false } }
                'Element' {
                    if ($seen -ge $expected.Count) { return $false }
                    if ($reader.Name -cne $expected[$seen] -or $reader.NamespaceURI -cne '' -or $reader.Depth -ne $seen) { return $false }
                    if ($seen -lt 3) {
                        if ($reader.HasAttributes -or $reader.IsEmptyElement) { return $false }
                    } else {
                        if (-not $reader.IsEmptyElement -or $reader.AttributeCount -ne 2) { return $false }
                        if ($reader.GetAttribute('cacheControlMode') -cne 'UseMaxAge') { return $false }
                        $age = $reader.GetAttribute('cacheControlMaxAge')
                        if ($null -eq $age -or $age -cnotmatch '^[0-9]{1,3}\.[0-9]{2}:[0-9]{2}:[0-9]{2}\z') { return $false }
                        $span = [TimeSpan]::Zero
                        if (-not [TimeSpan]::TryParseExact($age, 'd\.hh\:mm\:ss', [Globalization.CultureInfo]::InvariantCulture, [ref]$span)) { return $false }
                        if ($span -le [TimeSpan]::Zero) { return $false }
                    }
                    $seen++
                }
                'EndElement' { $ended++ }
                default { return $false }
            }
        }
    } catch {
        return $false
    } finally {
        if ($null -ne $reader) { $reader.Dispose() }
    }
    return ($seen -eq $expected.Count -and $ended -eq 3)
}

function Find-SecretViolations([string]$Text, [string]$Path, [bool]$AllowSynthetic) {
    $codes = New-Object 'System.Collections.Generic.HashSet[string]'
    $rules = @(
        @{ Code='CONNECTION_PASSWORD'; Pattern='(?i)\b(?:password|pwd)\s*=\s*(?:(?<quote>["''])(?<value>[^"''\r\n]*)\k<quote>|(?<value>[^;\s"''<>]+))' },
        @{ Code='KEY_OR_TOKEN_LITERAL'; Pattern='(?i)\b(?:validationKey|decryptionKey|client_secret|api_key|access_token|refresh_token)\s*[:=]\s*["''](?<value>[^"''\r\n]+)["'']' },
        @{ Code='SECRET_ASSIGNMENT'; Pattern='(?i)(?:\$(?:password|pwd|secret|clientSecret|apiKey|accessToken|refreshToken)|\b(?:Password|Pwd|ClientSecret|ApiKey)(?:\s+As\s+String)?)\s*=\s*["''](?<value>[^"''\r\n]+)["'']' },
        @{ Code='JSON_SECRET'; Pattern='(?i)["''](?:password|pwd|secret|clientSecret|apiKey|accessToken|refreshToken)["'']\s*:\s*["''](?<value>[^"''\r\n]+)["'']' },
        @{ Code='YAML_SECRET'; Pattern='(?im)^\s*(?:password|pwd|secret|client[_-]?secret|api[_-]?key|access[_-]?token|refresh[_-]?token)\s*:\s*(?:["''](?<value>[^"''\r\n]+)["'']|(?<value>[^\r\n#]+))\s*(?:#.*)?$' }
    )
    foreach ($rule in $rules) {
        foreach ($match in [regex]::Matches($Text, $rule.Pattern)) {
            $value = $match.Groups['value'].Value.Trim()
            # Dynamic expressions are code, not an embedded credential. Literal
            # fixture values must each carry an explicit marker; no file exemption.
            if ($value.Length -eq 0) { continue }
            if ($AllowSynthetic -and $rule.Code -eq 'CONNECTION_PASSWORD' -and
                -not $match.Groups['quote'].Success -and $value -cmatch '^\$[A-Za-z_][A-Za-z0-9_.]*$') { continue }
            if ($AllowSynthetic -and (Test-SyntheticValue $value)) { continue }
            [void]$codes.Add($rule.Code)
        }
    }
    foreach ($match in [regex]::Matches($Text, '(?is)<add\b[^>]*\bkey\s*=\s*["''](?<key>[^"'']+)["''][^>]*\bvalue\s*=\s*["''](?<value>[^"'']*)["''][^>]*>')) {
        if ($match.Groups['key'].Value -notmatch '(?i)password|secret|token|api[_-]?key') { continue }
        $value = $match.Groups['value'].Value
        if ($value.Length -gt 0 -and -not ($AllowSynthetic -and (Test-SyntheticValue $value))) { [void]$codes.Add('XML_SECRET_SETTING') }
    }
    if ($Text -match '(?i)-----BEGIN (?:RSA |EC |ENCRYPTED )?PRIVATE KEY-----') { [void]$codes.Add('PRIVATE_KEY_MATERIAL') }
    if ($Text -match '(?is)<RSAKeyValue>\s*<Modulus>[^<]+</Modulus>.*?<D>[^<]+</D>') { [void]$codes.Add('PRIVATE_RSA_XML') }
    if ($Text -match '(?i)dpapi-v1:[0-9a-f]{64}:[1-9][0-9]*:(?:TRANSACTIONAL|MARKETING):[0-9a-f]{32}|dpapi-v2:[A-Za-z0-9+/]{40,500}') { [void]$codes.Add('CREDENTIAL_REFERENCE') }
    # MACHINEKEY-CONFIG-SOURCE-1A: in a .example the only accepted form is one reference to the per-site file, without keys or other attributes.
    $isExample = $Path -match '(?i)\.example$'
    $machineKeyReference = $isExample -and [regex]::Matches($Text, '(?i)<machineKey\b').Count -eq 1 -and [regex]::Matches($Text, '<machineKey configSource="machineKey\.config" />').Count -eq 1
    if (($isExample -or -not $AllowSynthetic) -and $Text -match '(?i)<machineKey\b' -and -not $machineKeyReference) { [void]$codes.Add('INSTALLATION_MACHINE_KEY') }
    foreach ($code in $codes) { [pscustomobject]@{Path=$Path;Code=$code} }
}

function Invoke-GuardSelfTest {
    $marker='KS-DBCFG-FIXTURE-guard-value'
    $connectionName='Pass'+'word'
    $shortName='P'+'wd'
    $jsonName='pass'+'word'
    $cases=@(
        @{Name='empty-connection';Text='<add name="EntropicConnectionString" connectionString="" />';Path='web.config.example';Source=$false;Fail=$false},
        @{Name='empty-connection-file-example';Text='<connectionStrings><clear /><add name="EntropicConnectionString" providerName="MySql.Data.MySqlClient" connectionString="" /></connectionStrings>';Path='connectionStrings.config.example';Source=$false;Fail=$false},
        @{Name='filled-connection-file-example';Text=('<add name="EntropicConnectionString" connectionString="Server=x;'+$shortName+'='+('not-'+'a-fixture')+';" />');Path='connectionStrings.config.example';Source=$false;Fail=$true},
        @{Name='marked-fixture';Text=($connectionName+'='+$marker+';');Path='Tools/Test-Fixture.ps1';Source=$true;Fail=$false},
        @{Name='marked-artifact-still-secret';Text=($connectionName+'='+$marker+';');Path='release.txt';Source=$false;Fail=$true},
        @{Name='unmarked-source';Text=($connectionName+'='+('not-'+'a-fixture')+';');Path='candidate.vb';Source=$true;Fail=$true},
        @{Name='second-secret-same-line';Text=($connectionName+'='+$marker+'; '+$shortName+'='+('not-'+'a-fixture')+';');Path='candidate.vb';Source=$true;Fail=$true},
        @{Name='dynamic-expression';Text='$builder.Password = $secureValue';Path='candidate.ps1';Source=$true;Fail=$false},
        @{Name='machine-key-config-source-example';Text=('<machine'+'Key configSource="machineKey.config" />');Path='web.config.example';Source=$false;Fail=$false},
        @{Name='machine-key-config-source-extra';Text=('<machine'+'Key configSource="machineKey.config" applicationName="x" />');Path='web.config.example';Source=$false;Fail=$true},
        @{Name='machine-key-config-source-twice';Text=('<machine'+'Key configSource="machineKey.config" /><machine'+'Key configSource="machineKey.config" />');Path='web.config.example';Source=$false;Fail=$true},
        @{Name='machine-key-config-source-other-path';Text=('<machine'+'Key configSource="other.config" />');Path='web.config.example';Source=$false;Fail=$true},
        @{Name='machine-key-config-source-in-docs';Text=('<machine'+'Key configSource="machineKey.config" />');Path='docs/x.md';Source=$false;Fail=$true},
        @{Name='machine-key-config-source-in-config';Text=('<machine'+'Key configSource="machineKey.config" />');Path='Public/web.config.example';Source=$false;Fail=$false},
        @{Name='machine-key-template';Text=('<machine'+'Key validationKey="'+$marker+'" />');Path='web.config.example';Source=$true;Fail=$true},
        @{Name='json-secret';Text=('{"'+$jsonName+'":"'+('not-'+'a-fixture')+'"}');Path='new.json';Source=$true;Fail=$true},
        @{Name='xml-secret-setting';Text=('<add key="ApiToken" value="'+('not-'+'a-fixture')+'" />');Path='new.config';Source=$true;Fail=$true},
        @{Name='xml-empty-setting';Text='<add key="ApiToken" value="" />';Path='web.config.example';Source=$false;Fail=$false},
        @{Name='quoted-password';Text=($shortName+'="'+('not-'+'a-fixture')+'";');Path='candidate.vb';Source=$true;Fail=$true},
        @{Name='quoted-dollar';Text=($shortName+'="$unmarkedLiteral";');Path='candidate.vb';Source=$true;Fail=$true},
        @{Name='json-dollar';Text=('{"'+$jsonName+'":"$unmarkedLiteral"}');Path='new.json';Source=$true;Fail=$true},
        @{Name='artifact-dollar';Text=($connectionName+'=$unmarkedLiteral;');Path='release.txt';Source=$false;Fail=$true},
        @{Name='artifact-bracket';Text=($connectionName+'=[unmarkedLiteral];');Path='release.txt';Source=$false;Fail=$true},
        @{Name='multiline-rsa';Text=("<RSA"+'KeyValue><Modulus>synthetic</Modulus>'+"`n"+'<D>synthetic</D></RSA'+'KeyValue>');Path='release.txt';Source=$false;Fail=$true},
        @{Name='yaml-dollar';Text=($jsonName+': "$unmarkedLiteral"');Path='release.yml';Source=$false;Fail=$true},
        @{Name='yaml-bracket';Text=($jsonName+': [unmarkedLiteral]');Path='release.yaml';Source=$false;Fail=$true},
        @{Name='yaml-inline-comment';Text=($jsonName+': "$unmarkedLiteral" # synthetic comment');Path='release.yaml';Source=$false;Fail=$true}
    )
    foreach($case in $cases){
        $found=@(Find-SecretViolations $case.Text $case.Path $case.Source)
        if (($found.Count -gt 0) -ne $case.Fail) { throw 'SECRETS_GUARD_SELFTEST_FAILED' }
    }
    $privateCases=@('web.config','folder/Web.config','machineKey.config','Public/MachineKey.Config','a/b/MACHINEKEY.CONFIG','connectionStrings.config','Public/ConnectionStrings.Config','a/b/CONNECTIONSTRINGS.CONFIG','appSettings.config','Public/AppSettings.Config','a/b/APPSETTINGS.CONFIG','new.pfx','App_Data/new.json','.env','.env.local','recovery.dpapi','config.bak')
    foreach($path in $privateCases) {
        if(-not (Test-PrivatePublicationPath $path)){throw 'SECRETS_GUARD_PATH_SELFTEST_FAILED'}
    }
    if(Test-PrivatePublicationPath 'web.config.example'){throw 'SECRETS_GUARD_EXAMPLE_REJECTED'}
    if(Test-PrivatePublicationPath 'connectionStrings.config.example'){throw 'SECRETS_GUARD_EXAMPLE_REJECTED'}
    if(Test-PrivatePublicationPath 'appSettings.config.example'){throw 'SECRETS_GUARD_EXAMPLE_REJECTED'}
    # SITE-STATIC-ASSETS-CACHE-1A: solo i due percorsi esatti, solo col contenuto della cache.
    foreach($path in (Get-ApprovedCacheConfigPaths)){
        if((Test-PrivatePublicationPath $path) -or (Test-PrivatePublicationPath $path -AllowApprovedSourceMigration)){throw 'SECRETS_GUARD_CACHE_CONFIG_PATH_REJECTED'}
    }
    foreach($path in @('public/assets/keepstore/web.config','Public/assets/images/Web.config','Public/assets/keepstore/sub/web.config','Public/assets/web.config','Public/assets/images/web.config.bak','x/Public/assets/images/web.config')){
        if(-not (Test-PrivatePublicationPath $path -AllowApprovedSourceMigration)){throw ('SECRETS_GUARD_CACHE_CONFIG_VARIANT_ACCEPTED '+$path)}
    }
    $cacheHead='<?xml version="1.0" encoding="utf-8"?>'+"`r`n"+'<!-- commento -->'+"`r`n"+'<configuration>'+"`r`n"+'  <system.webServer>'+"`r`n"+'    <staticContent>'+"`r`n"
    $cacheTail="`r`n"+'    </staticContent>'+"`r`n"+'  </system.webServer>'+"`r`n"+'</configuration>'+"`r`n"
    $cacheLine='      <clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="7.00:00:00" />'
    if(-not (Test-ApprovedCacheConfigText ($cacheHead+$cacheLine+$cacheTail))){throw 'SECRETS_GUARD_CACHE_CONFIG_VALID_REJECTED'}
    $badCache=@(
        ($cacheHead+$cacheTail),
        ($cacheHead+$cacheLine+"`r`n"+'      <mimeMap fileExtension=".x" mimeType="text/plain" />'+$cacheTail),
        ($cacheHead+'      <clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="7.00:00:00" httpExpires="x" />'+$cacheTail),
        ($cacheHead+'      <clientCache cacheControlMode="DisableCache" cacheControlMaxAge="7.00:00:00" />'+$cacheTail),
        ($cacheHead+'      <clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="7.25:00:00" />'+$cacheTail),
        ($cacheHead+'      <clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="0.00:00:00" />'+$cacheTail),
        ($cacheHead+'      <clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="7.00:00:00&#10;" />'+$cacheTail),
        ($cacheHead+$cacheLine+$cacheTail).Replace('<configuration>','<configuration><connectionStrings><add name="x" connectionString="y" /></connectionStrings>'),
        ($cacheHead+$cacheLine+$cacheTail).Replace('<system.webServer>','<system.webServer><directoryBrowse enabled="true" />'),
        ($cacheHead+$cacheLine+$cacheTail).Replace('<!-- commento -->','<!-- <handlers/> -->'),
        ($cacheHead+$cacheLine+$cacheTail).Replace('<?xml version="1.0" encoding="utf-8"?>','<?xml version="1.0"?><!DOCTYPE configuration [<!ENTITY e "x">]>'),
        ($cacheHead+$cacheLine+$cacheTail).Replace('<configuration>','<configuration xmlns="urn:x">'),
        ($cacheHead+$cacheLine+$cacheTail).Replace('</configuration>','</configuration><?pi x?>'),
        ($cacheHead+$cacheLine+$cacheTail).Replace('<staticContent>','<staticContent enableDocFooter="true">'),
        ($cacheHead+$cacheLine+$cacheTail).Replace('    </staticContent>','    testo</staticContent>'),
        ''
    )
    foreach($bad in $badCache){if(Test-ApprovedCacheConfigText $bad){throw ('SECRETS_GUARD_CACHE_CONFIG_BAD_ACCEPTED '+[array]::IndexOf($badCache,$bad))}}
    $migrationChecks=0
    foreach($migrationPrefix in @('20261027_ORDER_VAT_ID_SEMANTICS_P1_1A_','20261112_ORDER_DOCUMENT_NUMBER_OUT_P0B_1A_','20261112_ORDER_ROUNDING_HALF_UP_1A_','20261112_ORDER_TOTALS_DB_SOURCE_1A_','20261113_ORDER_CHAIN_UNIVERSAL_1A_')){
        foreach($suffix in @('preflight','forward','verify','rollback')){
            $path='Database Taikun/Migrations/'+$migrationPrefix+$suffix+'.sql'
            if(Test-PrivatePublicationPath $path -AllowApprovedSourceMigration){throw 'SECRETS_GUARD_APPROVED_SOURCE_REJECTED'}
            if(-not (Test-PrivatePublicationPath $path)){throw 'SECRETS_GUARD_SQL_ARTIFACT_ACCEPTED'}
            if(@(Find-SecretViolations ($connectionName+'='+$marker+';') $path $false).Count -eq 0){throw 'SECRETS_GUARD_APPROVED_SOURCE_SECRET_ACCEPTED'}
            $migrationChecks+=3
        }
    }
    foreach($diagnosticName in @('20261113_ROUTINE_DIAGNOSTIC_READONLY_1A.sql','20261113_ROUTINE_EXPORT_READONLY_1A.sql')){
        $path='Database Taikun/Diagnostics/'+$diagnosticName
        if(Test-PrivatePublicationPath $path -AllowApprovedSourceMigration){throw 'SECRETS_GUARD_APPROVED_SOURCE_REJECTED'}
        if(-not (Test-PrivatePublicationPath $path)){throw 'SECRETS_GUARD_SQL_ARTIFACT_ACCEPTED'}
        if(@(Find-SecretViolations ($connectionName+'='+$marker+';') $path $false).Count -eq 0){throw 'SECRETS_GUARD_APPROVED_SOURCE_SECRET_ACCEPTED'}
        $migrationChecks+=3
    }
    if(-not (Test-PrivatePublicationPath 'Database Taikun/Diagnostics/other.sql' -AllowApprovedSourceMigration)){throw 'SECRETS_GUARD_OTHER_SQL_ACCEPTED'}
    if(-not (Test-PrivatePublicationPath 'Database Taikun/Migrations/other.sql' -AllowApprovedSourceMigration)){throw 'SECRETS_GUARD_OTHER_SQL_ACCEPTED'}
    Write-Output ('SECRETS_GUARD_SELFTEST_PASS checks='+($cases.Count+$privateCases.Count+3+$migrationChecks))
}

function Invoke-GuardGitCandidateSelfTest {
    if([string]::IsNullOrWhiteSpace($TestRoot) -or -not [IO.Path]::IsPathRooted($TestRoot) -or
       -not (Test-Path -LiteralPath $TestRoot -PathType Container)){throw 'SECRETS_GUARD_TEST_ROOT_REQUIRED'}
    if($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5){throw 'SECRETS_GUARD_TEST_EXECUTOR_INVALID'}
    $root=[IO.Path]::GetFullPath($TestRoot).TrimEnd('\')
    $work=Join-Path $root ('guard-git-'+[Guid]::NewGuid().ToString('N'))
    $journal=Join-Path $root ('guard-git-resources-'+[Guid]::NewGuid().ToString('N')+'.json')
    @{Status='PLANNED';Directory=$work}|ConvertTo-Json|Set-Content -LiteralPath $journal -Encoding UTF8
    $results=New-Object 'System.Collections.Generic.List[object]'
    $executor=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $guardPath=$PSCommandPath
    function New-GuardFixture([string]$Name,[bool]$PrivateBaseline=$false) {
        $directory=Join-Path $work $Name
        New-Item -ItemType Directory -Path $directory|Out-Null
        $null=Invoke-GuardGit $directory @('init','--quiet')
        [IO.File]::WriteAllText((Join-Path $directory 'seed.txt'),'KS-DBCFG-FIXTURE-seed')
        $null=Invoke-GuardGit $directory @('add','--','seed.txt')
        if($PrivateBaseline){
            [IO.File]::WriteAllText((Join-Path $directory 'web.config'),'KS-DBCFG-FIXTURE-private')
            $null=Invoke-GuardGit $directory @('add','--','web.config')
        }
        $null=Invoke-GuardGit $directory @('-c','user.name=KS-DBCFG-FIXTURE','-c','user.email=fixture@example.invalid','-c','commit.gpgsign=false','commit','--quiet','-m','Synthetic baseline')
        $base=@(Invoke-GuardGit $directory @('rev-parse','HEAD'))[0]
        return [pscustomobject]@{Directory=$directory;Base=$base}
    }
    # GUARD-QUOTED-PATHS-1A: $ExactLine = una riga dell'uscita che deve esserci identica (percorso decodificato, senza TAB finale; i caratteri
    # non ASCII del nome valgono uno o due caratteri qualsiasi, perche passano dalla codifica della console).
    function Test-GuardEntrypoint($Fixture,[string]$Name,[bool]$Reject,[string]$ExpectedCode,[string[]]$Extra=@(),[string]$ExactLine='') {
        $arguments=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','RemoteSigned','-File',$guardPath,'-RepositoryRoot',$Fixture.Directory,'-BaseRef',$Fixture.Base)+$Extra
        $output=@(& $executor @arguments)
        $exit=$LASTEXITCODE
        $text=$output -join ' '
        $pass=if($Reject){$exit -eq 1 -and $text -match $ExpectedCode -and $text -notmatch 'SECRETS_GUARD_PASS'}else{$exit -eq 0 -and $text -match 'SECRETS_GUARD_PASS'}
        if($ExactLine -ne ''){
            $pattern='^'+(@($ExactLine.ToCharArray()|ForEach-Object {if([int]$_ -gt 127){'.{1,2}'}else{[regex]::Escape([string]$_)}}) -join '')+'$'
            $pass=$pass -and @($output|Where-Object {[string]$_ -cmatch $pattern}).Count -eq 1
        }
        $results.Add([pscustomobject]@{Name=$Name;Pass=[bool]$pass;Exit=$exit;ExpectedRejection=$Reject;Output=$output})
    }
    try {
        New-Item -ItemType Directory -Path $work|Out-Null
        foreach($name in @('staged','manifest','manifest-omits-private','deleted-working','modified-working','empty-casing')){
            $fixture=New-GuardFixture $name
            $fileName=if($name -eq 'empty-casing'){'WEB.CONFIG'}else{'web.config'}
            $private=Join-Path $fixture.Directory $fileName
            [IO.File]::WriteAllText($private,'')
            if($name -eq 'staged'){
                [IO.File]::WriteAllText((Join-Path $fixture.Directory '.gitignore'),'/web.config'+[Environment]::NewLine)
                $null=Invoke-GuardGit $fixture.Directory @('add','--force','--',$fileName)
            }else{$null=Invoke-GuardGit $fixture.Directory @('add','--',$fileName)}
            $extra=@()
            if($name.StartsWith('manifest')){
                $manifestPath=Join-Path $work 'explicit-manifest.json'
                $manifestText=if($name -eq 'manifest'){'["web.config"]'}else{'["seed.txt"]'}
                [IO.File]::WriteAllText($manifestPath,$manifestText)
                $extra=@('-CandidateManifestPath',$manifestPath)
            }
            if($name -eq 'deleted-working'){Remove-Item -LiteralPath $private}
            if($name -eq 'modified-working'){[IO.File]::WriteAllText($private,'KS-DBCFG-FIXTURE-working')}
            Test-GuardEntrypoint $fixture $name $true 'PRIVATE_PUBLICATION_PATH' $extra
        }
        # SITE-STATIC-ASSETS-CACHE-1A: i due web.config della cache passano dal percorso reale del guard (Git e artefatto).
        $cacheValid='<?xml version="1.0" encoding="utf-8"?>'+"`r`n"+'<configuration>'+"`r`n"+'  <system.webServer>'+"`r`n"+'    <staticContent>'+"`r`n"+'      <clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="1.00:00:00" />'+"`r`n"+'    </staticContent>'+"`r`n"+'  </system.webServer>'+"`r`n"+'</configuration>'+"`r`n"
        $cacheRel='Public/assets/images/web.config'
        foreach($case in @('cache-add','cache-one-line','cache-delete-only','cache-lowercase','cache-extra','cache-artifact','cache-artifact-bad')){
            $fixture=New-GuardFixture $case
            $rel=if($case -eq 'cache-lowercase'){'public/assets/images/web.config'}else{$cacheRel}
            $file=Join-Path $fixture.Directory $rel.Replace('/','\')
            New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force|Out-Null
            if($case -in @('cache-one-line','cache-delete-only','cache-artifact','cache-artifact-bad')){
                [IO.File]::WriteAllText($file,$cacheValid)
                $null=Invoke-GuardGit $fixture.Directory @('add','--',$rel)
                $null=Invoke-GuardGit $fixture.Directory @('-c','user.name=KS-DBCFG-FIXTURE','-c','user.email=fixture@example.invalid','-c','commit.gpgsign=false','commit','--quiet','-m','Synthetic cache config')
                $fixture=[pscustomobject]@{Directory=$fixture.Directory;Base=@(Invoke-GuardGit $fixture.Directory @('rev-parse','HEAD'))[0]}
            }
            $extra=@()
            switch($case){
                'cache-add' {[IO.File]::WriteAllText($file,$cacheValid)}
                'cache-lowercase' {[IO.File]::WriteAllText($file,$cacheValid)}
                'cache-one-line' {[IO.File]::WriteAllText($file,$cacheValid.Replace('1.00:00:00','3.00:00:00'))}
                'cache-delete-only' {[IO.File]::WriteAllText($file,$cacheValid.Replace('      <clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="1.00:00:00" />'+"`r`n",''))}
                'cache-extra' {[IO.File]::WriteAllText($file,$cacheValid.Replace('<system.webServer>','<system.webServer><directoryBrowse enabled="true" />'))}
                default {
                    $artifactRoot=Join-Path $work ($case+'-artifact')
                    $artifactFile=Join-Path $artifactRoot $cacheRel.Replace('/','\')
                    New-Item -ItemType Directory -Path (Split-Path -Parent $artifactFile) -Force|Out-Null
                    $artifactText=if($case -eq 'cache-artifact'){$cacheValid}else{$cacheValid.Replace('UseMaxAge','DisableCache')}
                    [IO.File]::WriteAllText($artifactFile,$artifactText)
                    $extra=@('-ArtifactRoot',$artifactRoot)
                }
            }
            if($case -in @('cache-add','cache-lowercase','cache-one-line','cache-delete-only','cache-extra')){$null=Invoke-GuardGit $fixture.Directory @('add','--',$rel)}
            switch($case){
                'cache-lowercase' {Test-GuardEntrypoint $fixture $case $true 'PRIVATE_PUBLICATION_PATH'}
                {$_ -in @('cache-delete-only','cache-extra','cache-artifact-bad')} {Test-GuardEntrypoint $fixture $case $true 'APPROVED_CONFIG_CONTENT' $extra}
                default {Test-GuardEntrypoint $fixture $case $false '' $extra}
            }
        }
        foreach($destination in @('web.config','folder with spaces/Web.Config')){
            $fixture=New-GuardFixture ('rename-'+$results.Count)
            $parent=Split-Path -Parent (Join-Path $fixture.Directory $destination)
            if(-not (Test-Path -LiteralPath $parent)){New-Item -ItemType Directory -Path $parent|Out-Null}
            $null=Invoke-GuardGit $fixture.Directory @('mv','--','seed.txt',$destination)
            Test-GuardEntrypoint $fixture ('rename-'+$destination) $true 'PRIVATE_PUBLICATION_PATH'
        }
        $fixture=New-GuardFixture 'copy'
        $copyPath=('folder with spaces caf'+[char]0x00e8+'/Web.Release.config')
        New-Item -ItemType Directory -Path (Split-Path -Parent (Join-Path $fixture.Directory $copyPath))|Out-Null
        Copy-Item -LiteralPath (Join-Path $fixture.Directory 'seed.txt') -Destination (Join-Path $fixture.Directory $copyPath)
        $null=Invoke-GuardGit $fixture.Directory @('add','--',$copyPath)
        Test-GuardEntrypoint $fixture 'copy-unicode-spaces' $true 'PRIVATE_PUBLICATION_PATH'
        $fixture=New-GuardFixture 'empty-private'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory '.env'),'')
        $null=Invoke-GuardGit $fixture.Directory @('add','--','.env')
        Test-GuardEntrypoint $fixture 'empty-private' $true 'PRIVATE_PUBLICATION_PATH'
        $fixture=New-GuardFixture 'untracking' $true
        $private=Join-Path $fixture.Directory 'web.config'
        $before=(Get-FileHash -LiteralPath $private -Algorithm SHA256).Hash
        $null=Invoke-GuardGit $fixture.Directory @('rm','--cached','--','web.config')
        $locked=[IO.File]::Open($private,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        try {Test-GuardEntrypoint $fixture 'untracking-locked-private-not-read' $false ''}finally{$locked.Dispose()}
        if((Get-FileHash -LiteralPath $private -Algorithm SHA256).Hash -cne $before){throw 'SECRETS_GUARD_FIXTURE_PRESERVATION_FAILED'}
        $fixture=New-GuardFixture 'ignored'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory '.gitignore'),'/web.config'+[Environment]::NewLine)
        $null=Invoke-GuardGit $fixture.Directory @('add','--','.gitignore')
        $private=Join-Path $fixture.Directory 'web.config'
        [IO.File]::WriteAllText($private,'KS-DBCFG-FIXTURE-local')
        $manifestPath=Join-Path $work 'ignored-manifest.json'
        [IO.File]::WriteAllText($manifestPath,'["web.config"]')
        $locked=[IO.File]::Open($private,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        try {
            Test-GuardEntrypoint $fixture 'ignored-locked-no-manifest' $false ''
            Test-GuardEntrypoint $fixture 'ignored-locked-with-manifest' $false '' @('-CandidateManifestPath',$manifestPath)
        }finally{$locked.Dispose()}
        $fixture=New-GuardFixture 'template'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'web.config.example'),'<configuration/>')
        $null=Invoke-GuardGit $fixture.Directory @('add','--','web.config.example')
        Test-GuardEntrypoint $fixture 'template' $false ''
        $fixture=New-GuardFixture 'invalid-base'
        $fixture.Base='missing-fixture-ref'
        Test-GuardEntrypoint $fixture 'invalid-base' $true 'SECRETS_GUARD_GIT_FAILED'
        $fixture=New-GuardFixture 'git-error'
        [IO.File]::WriteAllBytes((Join-Path $fixture.Directory '.git\index'),[byte[]]@(1,2,3))
        Test-GuardEntrypoint $fixture 'metadata-read-error' $true 'SECRETS_GUARD_GIT_FAILED'
        $fixture=New-GuardFixture 'not-a-repo'
        $fixture.Directory=Join-Path $work 'not-a-git-repository'
        New-Item -ItemType Directory -Path $fixture.Directory|Out-Null
        Test-GuardEntrypoint $fixture 'git-not-repository' $true 'SECRETS_GUARD_GIT_FAILED'
        $fixture=New-GuardFixture 'reintroduced-identical' $true
        $null=Invoke-GuardGit $fixture.Directory @('rm','--cached','--','web.config')
        $null=Invoke-GuardGit $fixture.Directory @('-c','user.name=KS-DBCFG-FIXTURE','-c','user.email=fixture@example.invalid','-c','commit.gpgsign=false','commit','--quiet','-m','Synthetic untracking')
        $null=Invoke-GuardGit $fixture.Directory @('add','--','web.config')
        Test-GuardEntrypoint $fixture 'reintroduced-identical-to-base' $true 'PRIVATE_PUBLICATION_PATH'
        $fixture=New-GuardFixture 'committed-addition'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'web.config'),'')
        $null=Invoke-GuardGit $fixture.Directory @('add','--','web.config')
        $null=Invoke-GuardGit $fixture.Directory @('-c','user.name=KS-DBCFG-FIXTURE','-c','user.email=fixture@example.invalid','-c','commit.gpgsign=false','commit','--quiet','-m','Synthetic addition')
        Test-GuardEntrypoint $fixture 'already-committed-addition' $true 'PRIVATE_PUBLICATION_PATH'
        $fixture=New-GuardFixture 'ordinary-source'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'seed.txt'),'KS-DBCFG-FIXTURE-update')
        $null=Invoke-GuardGit $fixture.Directory @('add','--','seed.txt')
        Test-GuardEntrypoint $fixture 'ordinary-modification' $false ''
        # GUARD-QUOTED-PATHS-1A: ogni riga aggiunta e controllata e attribuita al file giusto, qualunque sia il nome o la configurazione di git.
        $pw=('pass'+'word')+'=KS-guard-intentionally-rejected'
        $accent=[string][char]0x00e8
        foreach($quotedCase in @(@('quoted-unicode',('caff'+$accent+'.txt')),@('space-tab','a b.txt'),@('unicode-space',('caff'+$accent+' x.txt')))){
            $fixture=New-GuardFixture $quotedCase[0]
            [IO.File]::WriteAllText((Join-Path $fixture.Directory $quotedCase[1]),$pw+"`n")
            $null=Invoke-GuardGit $fixture.Directory @('add','--',$quotedCase[1])
            Test-GuardEntrypoint $fixture $quotedCase[0] $true 'CONNECTION_PASSWORD' @() ('SECRETS_GUARD_REJECT CONNECTION_PASSWORD '+$quotedCase[1])
        }
        $fixture=New-GuardFixture 'content-header-null'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'plain.txt'),"++ note`n"+$pw+"`n")
        $null=Invoke-GuardGit $fixture.Directory @('add','--','plain.txt')
        Test-GuardEntrypoint $fixture 'content-header-null' $true 'CONNECTION_PASSWORD' @() 'SECRETS_GUARD_REJECT CONNECTION_PASSWORD plain.txt'
        $fixture=New-GuardFixture 'content-header-redirect'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'note.txt'),"++ b/fake.ps1`n"+('p'+'wd')+'=$ecret1'+"`n")
        $null=Invoke-GuardGit $fixture.Directory @('add','--','note.txt')
        Test-GuardEntrypoint $fixture 'content-header-redirect' $true 'CONNECTION_PASSWORD' @() 'SECRETS_GUARD_REJECT CONNECTION_PASSWORD note.txt'
        $fixture=New-GuardFixture 'no-newline-marker'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'seed.txt'),"KS-DBCFG-FIXTURE-other`n"+$pw)
        $null=Invoke-GuardGit $fixture.Directory @('add','--','seed.txt')
        Test-GuardEntrypoint $fixture 'no-newline-marker' $true 'CONNECTION_PASSWORD' @() 'SECRETS_GUARD_REJECT CONNECTION_PASSWORD seed.txt'
        $fixture=New-GuardFixture 'hostile-config'
        $lines=@(1..20|ForEach-Object {'line'+$_})
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'multi.txt'),($lines -join "`n")+"`n")
        $null=Invoke-GuardGit $fixture.Directory @('add','--','multi.txt')
        $null=Invoke-GuardGit $fixture.Directory @('-c','user.name=KS-DBCFG-FIXTURE','-c','user.email=fixture@example.invalid','-c','commit.gpgsign=false','commit','--quiet','-m','Synthetic multi')
        $fixture.Base=@(Invoke-GuardGit $fixture.Directory @('rev-parse','HEAD'))[0]
        foreach($setting in @(@('diff.noprefix','true'),@('diff.mnemonicPrefix','true'),@('diff.interHunkContext','10'),@('core.quotePath','false'),@('diff.dstPrefix','Z/'))){$null=Invoke-GuardGit $fixture.Directory (@('config')+$setting)}
        $lines[2]='changed3'; $lines[5]=$pw
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'multi.txt'),($lines -join "`n")+"`n")
        Test-GuardEntrypoint $fixture 'hostile-git-config' $true 'CONNECTION_PASSWORD' @() 'SECRETS_GUARD_REJECT CONNECTION_PASSWORD multi.txt'
        $fixture=New-GuardFixture 'binary-attribute'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory '.gitattributes'),"hidden.txt -diff`n")
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'hidden.txt'),$pw+"`n")
        $null=Invoke-GuardGit $fixture.Directory @('add','--','.gitattributes','hidden.txt')
        Test-GuardEntrypoint $fixture 'binary-attribute-text' $true 'BINARY_CONTENT_UNCHECKED' @() 'SECRETS_GUARD_REJECT BINARY_CONTENT_UNCHECKED hidden.txt'
        $fixture=New-GuardFixture 'unicode-fixture-ps1'
        $scriptName='modul'+$accent+' x.ps1'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory $scriptName),('$pass'+'word')+' = "KS-DBCFG-FIXTURE-allowed"'+"`n")
        $null=Invoke-GuardGit $fixture.Directory @('add','--',$scriptName)
        Test-GuardEntrypoint $fixture 'unicode-fixture-ps1' $false '' @() 'SECRETS_GUARD_PASS changed_files=1'
        $fixture=New-GuardFixture 'removed-dashes'
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'notes.txt'),"-- x`nkeep`n")
        $null=Invoke-GuardGit $fixture.Directory @('add','--','notes.txt')
        $null=Invoke-GuardGit $fixture.Directory @('-c','user.name=KS-DBCFG-FIXTURE','-c','user.email=fixture@example.invalid','-c','commit.gpgsign=false','commit','--quiet','-m','Synthetic notes')
        $fixture.Base=@(Invoke-GuardGit $fixture.Directory @('rev-parse','HEAD'))[0]
        [IO.File]::WriteAllText((Join-Path $fixture.Directory 'notes.txt'),"keep`n`n`nend`n")
        Test-GuardEntrypoint $fixture 'removed-dashes-empty-lines' $false '' @() 'SECRETS_GUARD_PASS changed_files=1'
        $fixture=New-GuardFixture 'binary-image'
        [IO.File]::WriteAllBytes((Join-Path $fixture.Directory 'badge.png'),[byte[]]@(0x89,0x50,0x4E,0x47,0x0D,0x0A,0x1A,0x0A,0,0,0,0x0D,0x49,0x48,0x44,0x52,0,0,0,1,0,0,0,1,8,6,0,0,0))
        $null=Invoke-GuardGit $fixture.Directory @('add','--','badge.png')
        Test-GuardEntrypoint $fixture 'binary-image-allowed' $false '' @() 'SECRETS_GUARD_PASS changed_files=0'
        # REPO-CLEANUP-VS-VETRINA-1A: diff oltre la capacita del tubo (> 64 KB) con byte Latin-1 (non UTF-8): la guardia non si blocca mai.
        # Cancellato per intero -> nessuna riga aggiunta; modificato con righe aggiunte ASCII -> PASS; riga aggiunta non UTF-8 -> rifiuto chiuso.
        $latin=New-Object byte[] 200000
        for($i=0;$i -lt $latin.Length;$i++){$latin[$i]=if(($i+1) % 61 -eq 0){[byte]10}elseif($i % 7 -eq 0){[byte]0xE8}else{[byte]0x61}}
        foreach($mode in @('deleted-latin1','modified-latin1-ascii','added-latin1')){
            $fixture=New-GuardFixture $mode
            $legacy=Join-Path $fixture.Directory 'legacy.js'
            [IO.File]::WriteAllBytes($legacy,$latin)
            $null=Invoke-GuardGit $fixture.Directory @('add','--','legacy.js')
            $null=Invoke-GuardGit $fixture.Directory @('-c','user.name=KS-DBCFG-FIXTURE','-c','user.email=fixture@example.invalid','-c','commit.gpgsign=false','commit','--quiet','-m','Synthetic legacy')
            $fixture.Base=@(Invoke-GuardGit $fixture.Directory @('rev-parse','HEAD'))[0]
            if($mode -eq 'deleted-latin1'){Remove-Item -LiteralPath $legacy}
            if($mode -eq 'modified-latin1-ascii'){[IO.File]::WriteAllBytes($legacy,[byte[]]($latin[0..10003]+[Text.Encoding]::ASCII.GetBytes("var ksFixture = 1;`n")))}
            if($mode -eq 'added-latin1'){[IO.File]::WriteAllBytes($legacy,[byte[]]($latin+[byte[]]@(0x76,0x61,0x72,0x20,0x61,0x3D,0x22,0xE8,0x22,0x3B,0x0A)))}
            Test-GuardEntrypoint $fixture $mode ($mode -eq 'added-latin1') 'SECRETS_GUARD_GIT_FAILED'
        }

        foreach($mode in @('allowed','secret','other-sql')){
            $fixture=New-GuardFixture ('vat-migration-'+$mode)
            $directory=Join-Path $fixture.Directory 'Database Taikun/Migrations'
            New-Item -ItemType Directory -Path $directory|Out-Null
            $relative=if($mode -eq 'other-sql'){'Database Taikun/Migrations/other.sql'}else{'Database Taikun/Migrations/20261027_ORDER_VAT_ID_SEMANTICS_P1_1A_forward.sql'}
            $text=if($mode -eq 'secret'){('pass'+'word')+'=''KS-DBCFG-FIXTURE-intentionally-rejected'';'}else{'SELECT 1;'}
            [IO.File]::WriteAllText((Join-Path $fixture.Directory $relative),$text)
            $null=Invoke-GuardGit $fixture.Directory @('add','--',$relative)
            Test-GuardEntrypoint $fixture ('vat-migration-'+$mode) ($mode -ne 'allowed') $(if($mode -eq 'secret'){'CONNECTION_PASSWORD'}elseif($mode -eq 'other-sql'){'PRIVATE_PUBLICATION_PATH'}else{''})
        }

        # Reuse actual ArtifactRoot entrypoint cases, not just the path predicate.
        $fixture=New-GuardFixture 'artifact-controls'
        $artifact=Join-Path $work 'artifact'
        New-Item -ItemType Directory -Path $artifact|Out-Null
        $passwordName='pass'+'word'
        $artifactCases=@(@{Name='safe';File='readme.txt';Text='public synthetic material';Reject=$false})
        foreach($extension in @('env','ini','toml','yml','yaml','','json','txt')){
            foreach($value in @('$KS-DBCFG-FIXTURE-literal','[KS-DBCFG-FIXTURE-literal]')){
                $text=if($extension -in @('yml','yaml')){$passwordName+': "'+$value+'"'}elseif($extension -eq 'json'){'{"'+$passwordName+'":"'+$value+'"}'}else{$passwordName+'="'+$value+'";'}
                $artifactCases+=@{Name=($extension+'-'+$artifactCases.Count);File=('release'+$(if($extension){'.'+$extension}else{''}));Text=$text;Reject=$true}
            }
        }
        $artifactCases+=@(
            @{Name='private-config-empty';File='WEB.CONFIG';Text='';Reject=$true},
            @{Name='private-recovery-empty';File='recovery.dpapi';Text='';Reject=$true},
            @{Name='rsa-multiline';File='rsa.xml';Text=('<RSA'+'KeyValue><Modulus>synthetic</Modulus>'+[Environment]::NewLine+'<D>synthetic</D></RSA'+'KeyValue>');Reject=$true},
            @{Name='pem';File='key.pem';Text=('-----BEGIN '+'PRIVATE KEY-----');Reject=$true},
            @{Name='yaml-comment';File='release.yml';Text=($passwordName+': "$KS-DBCFG-FIXTURE-literal" # comment');Reject=$true}
        )
        foreach($case in $artifactCases){
            $file=Join-Path $artifact $case.File
            [IO.File]::WriteAllText($file,$case.Text)
            Test-GuardEntrypoint $fixture ('artifact-'+$case.Name) $case.Reject 'SECRETS_GUARD_REJECTED' @('-ArtifactRoot',$artifact)
            Remove-Item -LiteralPath $file
        }
        $gitCount=$results.Count-$artifactCases.Count
        $failures=@($results|Where-Object {-not $_.Pass})
        @{Status=$(if($failures.Count){'FAIL'}else{'PASS'});GitCases=$gitCount;ArtifactCases=$artifactCases.Count;Results=$results.ToArray()}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $root 'guard-git-candidate-results.json') -Encoding UTF8
        if($failures.Count){throw 'SECRETS_GUARD_CANDIDATE_SELFTEST_FAILED'}
        Write-Output ('SECRETS_GUARD_GIT_CANDIDATE_SELFTEST_PASS cases='+$gitCount+' artifacts='+$artifactCases.Count)
    }finally{
        $full=[IO.Path]::GetFullPath($work)
        if(-not $full.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase) -or (Split-Path -Leaf $full) -notmatch '^guard-git-[0-9a-f]{32}$'){throw 'SECRETS_GUARD_TEST_CLEANUP_INVALID'}
        if(Test-Path -LiteralPath $full){Remove-Item -LiteralPath $full -Recurse -Force}
        @{Status='CLEANED';Directory=$work;DirectoryExists=(Test-Path -LiteralPath $work)}|ConvertTo-Json|Set-Content -LiteralPath $journal -Encoding UTF8
    }
}

function Invoke-DatabaseSecretsGuard {
    if($SelfTest){Invoke-GuardSelfTest;return}
    if($GitCandidateSelfTest){Invoke-GuardGitCandidateSelfTest;return}
    $repo=[IO.Path]::GetFullPath($RepositoryRoot)
    if($BaseRef -notmatch '^[A-Za-z0-9][A-Za-z0-9._/-]*$'){throw 'SECRETS_GUARD_BASE_INVALID'}
    $resolved=@(Invoke-GuardGit $repo @('rev-parse','--verify',($BaseRef+'^{commit}')))
    if($resolved.Count -ne 1 -or $resolved[0] -notmatch '^[0-9a-f]{40}$'){throw 'SECRETS_GUARD_BASE_INVALID'}
    $head=@(Invoke-GuardGit $repo @('rev-parse','--verify','HEAD^{commit}'))
    if($head.Count -ne 1 -or $head[0] -notmatch '^[0-9a-f]{40}$'){throw 'SECRETS_GUARD_METADATA_INVALID'}
    # Inspect both cumulative and staged candidate metadata BEFORE any content
    # or manifest processing. A manifest can never exempt an indexed path.
    $privatePaths=@(foreach($reference in @($resolved[0],$head[0])|Select-Object -Unique){Get-GuardPrivateIntroductions $repo $reference})
    if($privatePaths.Count -gt 0){
        foreach($privatePath in @($privatePaths|Sort-Object -Unique)){Write-Output ('SECRETS_GUARD_REJECT PRIVATE_PUBLICATION_PATH '+$privatePath)}
        throw 'SECRETS_GUARD_REJECTED'
    }
    $texts=@{}
    # Read only newly added lines of the current delta. Never request or print
    # operational web.config, removed lines, history, dumps, logs or old copies.
    # --diff-filter=d: a file deleted as a whole has no added line, so its old text is never requested (REPO-CLEANUP-VS-VETRINA-1A).
    # GUARD-QUOTED-PATHS-1A: formato fissato sulla riga di comando, qualunque sia la configurazione di git (prefissi, contesto fra i blocchi,
    # textconv, percorsi relativi, rinomine, quotatura dei nomi); poi controllo incrociato con --numstat -z (nomi esatti e righe aggiunte).
    $diffOptions=@('-c','core.quotePath=true','diff','--no-ext-diff','--no-color','--no-textconv','--no-relative','--no-renames','--src-prefix=a/','--dst-prefix=b/','--unified=0','--inter-hunk-context=0','--diff-filter=d')
    $pathspec=@($resolved[0],'--','.',':(exclude)web.config',':(exclude)Web.config')
    $parsed=Read-GuardPatch @(Invoke-GuardGit $repo ($diffOptions+$pathspec) -PatchLines)
    # senza --unified (che aggiungerebbe la patch dopo il numstat)
    $rawStat=[string](Invoke-GuardGit $repo (@('-c','core.quotePath=true','diff','--no-ext-diff','--no-color','--no-textconv','--no-relative','--no-renames','--diff-filter=d','--numstat','-z')+$pathspec) -RawOutput)
    if($rawStat.Length -gt 0 -and -not $rawStat.EndsWith([string][char]0)){throw 'SECRETS_GUARD_GIT_FAILED'}
    $binaryViolations=@()
    $expectedCounts=New-Object 'System.Collections.Generic.Dictionary[string,int]' ([StringComparer]::Ordinal)
    foreach($record in @($rawStat.Split([char]0)|Where-Object {$_ -cne ''})){
        $stat=[regex]::Match($record,'(?s)^([0-9]+|-)\t([0-9]+|-)\t(.+)$')
        if(-not $stat.Success){throw 'SECRETS_GUARD_GIT_FAILED'}
        $statPath=$stat.Groups[3].Value
        if($stat.Groups[1].Value -ceq '-' -or $stat.Groups[2].Value -ceq '-'){
            $extension=[IO.Path]::GetExtension($statPath).TrimStart('.').ToLowerInvariant()
            if($script:GuardBinaryExtensions -notcontains $extension){$binaryViolations+=@([pscustomobject]@{Path=$statPath;Code='BINARY_CONTENT_UNCHECKED'})}
            continue
        }
        if([int]$stat.Groups[1].Value -gt 0){$expectedCounts[$statPath]=[int]$stat.Groups[1].Value}
    }
    if($expectedCounts.Count -ne $parsed.Counts.Count){throw 'SECRETS_GUARD_GIT_FAILED'}
    foreach($statPath in $expectedCounts.Keys){
        if(-not $parsed.Counts.ContainsKey($statPath) -or $parsed.Counts[$statPath] -ne $expectedCounts[$statPath]){throw 'SECRETS_GUARD_GIT_FAILED'}
    }
    foreach($path in $parsed.Texts.Keys){
        if($texts.ContainsKey($path)){[void]$texts[$path].Append($parsed.Texts[$path].ToString())}else{$texts[$path]=$parsed.Texts[$path]}
    }
    if(-not [string]::IsNullOrWhiteSpace($CandidateManifestPath)){
        $parsedManifest=Get-Content -LiteralPath $CandidateManifestPath -Raw|ConvertFrom-Json
        $candidates=@($parsedManifest|ForEach-Object {$_})
        $rawBasePaths=[string](Invoke-GuardGit $repo @('ls-tree','-r','--name-only','-z',$resolved[0],'--') -RawOutput)
        if($rawBasePaths.Length -gt 0 -and -not $rawBasePaths.EndsWith([string][char]0)){throw 'SECRETS_GUARD_METADATA_INVALID'}
        $basePaths=@($rawBasePaths.Split([char]0)|Where-Object {$_ -cne ''})
        $baseNames=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
        foreach($basePath in $basePaths){[void]$baseNames.Add($basePath)}
        foreach($relative in $candidates){
            if($relative -isnot [string] -or [IO.Path]::IsPathRooted($relative)){throw 'SECRETS_GUARD_MANIFEST_INVALID'}
            if($relative -match '^(?i:web\.config)$'){continue}
            $full=[IO.Path]::GetFullPath((Join-Path $repo $relative))
            if(-not $full.StartsWith($repo.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'SECRETS_GUARD_MANIFEST_INVALID'}
            if(-not (Test-Path -LiteralPath $full -PathType Leaf)){throw 'SECRETS_GUARD_CANDIDATE_MISSING'}
            if(-not $baseNames.Contains($relative.Replace('\','/'))){$texts[$relative]=[IO.File]::ReadAllText($full)}
        }
    }
    $violations=@($binaryViolations)
    # SITE-STATIC-ASSETS-CACHE-1A: i due web.config approvati si controllano sul file INTERO a ogni esecuzione, non sulle sole righe
    # aggiunte (una modifica che cancella soltanto non ha righe aggiunte, ma puo rendere attivo del testo).
    foreach($approved in (Get-ApprovedCacheConfigPaths)){
        $approvedFull=Join-Path $repo $approved.Replace('/','\')
        if(-not (Test-Path -LiteralPath $approvedFull -PathType Leaf)){continue}
        $approvedText=[IO.File]::ReadAllText($approvedFull)
        if(-not (Test-ApprovedCacheConfigText $approvedText)){$violations+=@([pscustomobject]@{Path=$approved;Code='APPROVED_CONFIG_CONTENT'})}
        $violations+=@(Find-SecretViolations $approvedText $approved $false)
    }
    foreach($relative in $texts.Keys){
        if(Test-PrivatePublicationPath $relative -AllowApprovedSourceMigration){$violations+=@([pscustomobject]@{Path=$relative;Code='PRIVATE_PUBLICATION_PATH'})}
        $allowFixture=($relative -match '(?i)\.(?:ps1|vb)$')
        $violations+=@(Find-SecretViolations ([string]$texts[$relative]) $relative $allowFixture)
    }
    if(-not [string]::IsNullOrWhiteSpace($ArtifactRoot)){
        $artifact=[IO.Path]::GetFullPath($ArtifactRoot).TrimEnd('\')
        if(-not (Test-Path -LiteralPath $artifact -PathType Container)){throw 'SECRETS_GUARD_ARTIFACT_MISSING'}
        $items=@(Get-ChildItem -LiteralPath $artifact -Recurse -Force)
        foreach($item in $items){
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'SECRETS_GUARD_ARTIFACT_REPARSE'}
            if($item.PSIsContainer){continue}
            $relative=$item.FullName.Substring($artifact.Length+1)
            if(Test-PrivatePublicationPath $relative){$violations+=@([pscustomobject]@{Path=$relative;Code='PRIVATE_PUBLICATION_PATH'})}
            elseif(($relative.Replace('\','/') -cin (Get-ApprovedCacheConfigPaths)) -and -not (Test-ApprovedCacheConfigText ([IO.File]::ReadAllText($item.FullName)))){$violations+=@([pscustomobject]@{Path=$relative;Code='APPROVED_CONFIG_CONTENT'})}
            if($item.Extension -in @('','.ps1','.vb','.aspx','.ascx','.master','.ashx','.asax','.xml','.json','.html','.js','.css','.md','.txt','.config','.example','.env','.ini','.yml','.yaml','.toml','.pem')){
                $violations+=@(Find-SecretViolations ([IO.File]::ReadAllText($item.FullName)) $relative $false)
            }
        }
    }
    if($violations.Count -gt 0){
        foreach($violation in @($violations|Sort-Object Path,Code -Unique)){Write-Output ('SECRETS_GUARD_REJECT '+$violation.Code+' '+$violation.Path)}
        throw 'SECRETS_GUARD_REJECTED'
    }
    Write-Output ('SECRETS_GUARD_PASS changed_files='+$texts.Count)
}

if($MyInvocation.InvocationName -ne '.'){
    try {Invoke-DatabaseSecretsGuard} catch {
        Write-Verbose ('SECRETS_GUARD_EXCEPTION_TYPE='+$_.Exception.GetType().FullName+' LOCATION='+$_.InvocationInfo.ScriptLineNumber)
        Write-Verbose ('SECRETS_GUARD_BASE_EXCEPTION='+$_.Exception.GetBaseException().GetType().FullName+' HRESULT='+$_.Exception.GetBaseException().HResult)
        if($_.Exception.GetBaseException() -is [ComponentModel.Win32Exception]){Write-Verbose ('SECRETS_GUARD_NATIVE_CODE='+$_.Exception.GetBaseException().NativeErrorCode)}
        $code=[string]$_.Exception.Message
        if($code -notmatch '^SECRETS_GUARD_[A-Z0-9_]+$'){$code='SECRETS_GUARD_FAILED'}
        Write-Output $code
        exit 1
    }
}
