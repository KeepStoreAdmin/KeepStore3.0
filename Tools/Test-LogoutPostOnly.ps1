[CmdletBinding()]
param([string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [switch]$SkipMutants, [switch]$SkipBrowser, [string]$EvidenceDirectory = '')

# LOGOUT-POST-ONLY-1A (prima LOGOUT-QUERY-VALIDATION-1A). Si esce solo con un POST a logout.aspx che porta il gettone anti-falsificazione
# della sessione, inviato dal form ksLogoutForm del master (dopo form1) con i pulsanti <button form="ksLogoutForm"> della barra
# dell'account, del riquadro Esci di myaccount e della conferma di logout.aspx. Prima ogni GET faceva uscire: bastava un link o un rinvio
# da un altro sito. Prova sul LAB (https, 127.0.0.1, porta 18843) con la guardia comune:
#  F  struttura: form dedicato con il gettone, tre pulsanti col solo attributo form (nessun onclick);
#  G  GET, GET e HEAD con query (anche sporca), metodo non ammesso: nessuna uscita, sessione (controllata senza il dispositivo) e
#     dispositivo ricordato (rigiocato da solo in un jar nuovo, dopo un controllo positivo) ancora validi; 303 no-store e 405;
#  P  POST senza gettone, con un gettone sbagliato o di un'altra sessione: nessuna uscita; POST col gettone letto dal ksLogoutForm della
#     pagina (anche con query e testo sporchi nel corpo): 303 no-store, cookie del dispositivo cancellato sul 303, sessione chiusa,
#     dispositivo revocato; pagina di uscita; solo dispositivo senza sessione: conferma e uscita; visitatore anonimo;
#  B  browser: Invio in password.aspx non esce, Esci dopo una convalida fallita esce, riquadro di myaccount, conferma di logout.aspx;
#  M  mutanti scritti sul sito e poi tolti, uccisi per la causa del mutante; un esito inatteso o un accesso fallito e un errore.
# Mai valori di cookie, gettoni o password in output. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
if ($SitePath -notmatch '^C:\\Temp\\KeepStoreRegOrderLab-[0-9]+\\site$') { Write-Host 'LOGOUT_POST_ONLY FAIL: il sito di prova deve essere quello del LAB'; exit 1 }
$files = @('logout.aspx', 'logout.aspx.vb', 'Page.master', 'Page.master.vb', 'Public\ui\controls\AccountSidebar.ascx', 'Public\ui\controls\AccountSidebar.ascx.vb',
    'App_Code\KeepStoreAccountTiles.vb', 'Public\assets\keepstore\css\account-ui.css', 'Public\assets\keepstore\css\account-hub-ui.css', 'Public\assets\keepstore\css\tenant-accent.css')
$stayName = '__Host-KeepStoreStay'

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { Write-Host 'LOGOUT_POST_ONLY FAIL: sito LAB non disponibile o non allineato'; Close-LabSite; exit 1 }

$repoBytes = @{}; $origBytes = @{}
foreach ($f in $files) {
    $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f))
    $sp = Join-Path $SitePath $f
    $origBytes[$f] = if (Test-Path -LiteralPath $sp) { [IO.File]::ReadAllBytes($sp) } else { $null }
}
function Wait-Site {
    $ok = 0
    for ($i = 0; $i -lt 80; $i++) {
        $st = (& curl.exe --noproxy '*' -s -o NUL -w '%{http_code}' --max-time 180 --resolve 'www.taikun.it:18843:127.0.0.1' ($base + '/search_complete.aspx')) -join ''
        if ($st -eq '301') { $ok++; if ($ok -ge 2) { return } } else { $ok = 0 }
        Start-Sleep -Seconds 3
    }
    throw 'SITE_NOT_BACK'
}
function Write-SiteFiles([hashtable]$set) {
    foreach ($f in $set.Keys) {
        $p = Join-Path $SitePath $f
        if ($null -eq $set[$f]) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } } else { [IO.File]::WriteAllBytes($p, $set[$f]) }
    }
    Start-Sleep -Seconds 3; Wait-Site
}
function Mutate([byte[]]$bytes, [string]$old, [string]$new, [string]$tag) {
    $pre = New-Object byte[] 0; $t = $utf8.GetString($bytes)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $pre = [byte[]](0xEF, 0xBB, 0xBF); $t = $utf8.GetString($bytes, 3, $bytes.Length - 3) }
    if (-not $t.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $tag) }
    return [byte[]]($pre + $utf8.GetBytes($t.Replace($old, $new)))
}
function New-Jar { return (Join-Path $tmp ('j' + [Guid]::NewGuid().ToString('N') + '.txt')) }
# 'in' (200 senza rinvio) o 'out' (302 ad accessonegato); ogni altro esito e un errore della prova.
function Get-AuthState([string]$jar) {
    $r = Invoke-Http '/documenti.aspx?t=4' $jar
    if ($r.Status -eq 302 -and $r.Location -match '^(https://www\.taikun\.it:18843)?/documenti\.aspx\?t=4$') { $r = Invoke-Http '/documenti.aspx?t=4' $jar }
    if ($r.Status -eq 200 -and $r.Location -eq '') { return 'in' }
    if ($r.Status -eq 302 -and $r.Location -match '^(https://www\.taikun\.it:18843)?/accessonegato\.aspx') { return 'out' }
    throw ('ESITO_INATTESO documenti ' + $r.Status + ' ' + $r.Location)
}
# Solo la sessione: copia del jar senza il cookie del dispositivo (il ripristino non puo mascherare una sessione chiusa).
function Get-SessionState([string]$jar) {
    $copy = New-Jar
    $lines = @([IO.File]::ReadAllLines($jar) | Where-Object { $c = $_.Split("`t"); -not ($c.Count -ge 7 -and $c[5] -eq $stayName) })
    [IO.File]::WriteAllLines($copy, [string[]]$lines)
    return (Get-AuthState $copy)
}
function New-StayJar([string]$value) {
    $rj = New-Jar
    [IO.File]::WriteAllLines($rj, [string[]]@(('www.taikun.it' + "`t" + 'FALSE' + "`t" + '/' + "`t" + 'TRUE' + "`t" + '0' + "`t" + $stayName + "`t" + $value)))
    return $rj
}
function Get-DeviceState([string]$value) { if ($value -eq '') { return 'none' }; return (Get-AuthState (New-StayJar $value)) }
function Invoke-Raw([string]$method, [string]$path, [string]$jar, [string]$body = '') {
    $h = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt'); $o = Join-Path $tmp ('o' + [Guid]::NewGuid().ToString('N') + '.txt')
    $a = @('--noproxy', '*', '-s', '--max-time', '180', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-b', $jar, '-c', $jar, '-D', $h, '-o', $o)
    if ($method -eq 'HEAD') { $a += '-I' } else { $a += @('-X', $method) }
    if ($body -ne '') {
        $bf = Join-Path $tmp ('d' + [Guid]::NewGuid().ToString('N') + '.txt'); [IO.File]::WriteAllText($bf, $body)
        $a += @('-H', ('Origin: ' + $base), '-H', ('Referer: ' + $base + '/myaccount.aspx'), '--data-binary', ('@' + $bf))
    }
    $null = & curl.exe @a ($base + $path)
    $hd = if (Test-Path -LiteralPath $h) { [IO.File]::ReadAllText($h) } else { '' }
    $bd = if ($method -ne 'HEAD' -and (Test-Path -LiteralPath $o)) { [IO.File]::ReadAllText($o) } else { '' }
    $st = 0; $m = [regex]::Match($hd, '^HTTP/\S+\s+(\d+)'); if ($m.Success) { $st = [int]$m.Groups[1].Value }
    $loc = ''; $m = [regex]::Match($hd, '(?im)^Location:\s*(\S+)'); if ($m.Success) { $loc = $m.Groups[1].Value }
    return [pscustomobject]@{ Status = $st; Location = $loc; Headers = $hd; Body = $bd }
}
# Gettone del solo form ksLogoutForm (non di un altro campo della pagina).
function Get-LogoutForm([string]$html) {
    $m = [regex]::Match($html, '(?s)<form id="ksLogoutForm" method="post" action="([^"]*)">(.*?)</form>')
    if (-not $m.Success) { return $null }
    $t = [regex]::Match($m.Groups[2].Value, '<input type="hidden" name="csrfToken" value="([^"]+)" />')
    return [pscustomobject]@{ Action = $m.Groups[1].Value; Token = $(if ($t.Success) { [Net.WebUtility]::HtmlDecode($t.Groups[1].Value) } else { '' }); Index = $m.Index }
}
function Get-PageToken([string]$path, [string]$jar) {
    $p = Invoke-Http $path $jar
    $f = Get-LogoutForm $p.Body
    if ($p.Status -ne 200 -or $null -eq $f -or $f.Token -eq '') { throw ('PRECONDIZIONE gettone non trovato in ' + $path + ' (' + $p.Status + ')') }
    return $f.Token
}
function New-SignedIn([bool]$stay) {
    $jar = New-Jar
    $null = Invoke-Login $jar $stay
    if ((Get-SessionState $jar) -ne 'in') { throw 'PRECONDIZIONE accesso preliminare non riuscito' }
    $v = Get-JarValue $jar $stayName
    if ($stay -and (Get-DeviceState $v) -ne 'in') { throw 'PRECONDIZIONE dispositivo non valido prima della prova' }
    return [pscustomobject]@{ Jar = $jar; Stay = $v }
}
function Test-Clean303($r) { return ($r.Status -eq 303 -and $r.Location -match '^(https://www\.taikun\.it:18843)?/logout\.aspx$' -and $r.Body.Trim() -eq '' -and $r.Headers -match '(?im)^Cache-Control:[^\r\n]*no-store') }
function Get-Body([string]$token, [string]$extra = '') { $b = 'csrfToken=' + [Uri]::EscapeDataString($token); if ($extra -ne '') { $b += '&' + $extra }; return $b }
# Un'uscita valida: 303 pulito, cookie del dispositivo cancellato sul 303, sessione chiusa, dispositivo revocato.
function Invoke-ValidLogout([string]$query, [string]$extra) {
    $s = New-SignedIn $true
    $tok = Get-PageToken '/myaccount.aspx' $s.Jar
    $r = Invoke-Raw 'POST' ('/logout.aspx' + $query) $s.Jar (Get-Body $tok $extra)
    $sc = Get-SetCookie $r.Headers $stayName
    return [pscustomobject]@{ R = $r; Cleared = ($sc.Found -and $sc.Empty); Session = (Get-SessionState $s.Jar); Device = (Get-DeviceState $s.Stay); Jar = $s.Jar }
}
function Test-ValidLogout($c) { return ((Test-Clean303 $c.R) -and $c.Cleared -and $c.Session -eq 'out' -and $c.Device -eq 'out') }
function Get-Describe($c) { return ($c.R.Status.ToString() + ' ' + $c.R.Location + ', cookie tolto ' + $c.Cleared + ', sessione ' + $c.Session + ', dispositivo ' + $c.Device) }

$exit = 0
$b = $null
try {
    Write-SiteFiles $repoBytes
    # --- F. struttura ---
    $s0 = New-SignedIn $false
    $acc = Invoke-Http '/myaccount.aspx' $s0.Jar
    $lf = Get-LogoutForm $acc.Body
    $form1End = $acc.Body.IndexOf('</form>')
    Check ($null -ne $lf -and $lf.Action -match '^/logout\.aspx$' -and $lf.Token -ne '' -and $lf.Index -gt $form1End -and $form1End -gt 0) 'F1 myaccount: ksLogoutForm dopo form1, POST a logout.aspx, con il gettone'
    Check ($acc.Body -match '<li><button type="submit" form="ksLogoutForm" class="ks-account-tile">' -and $acc.Body -notmatch '<a class="ks-account-tile" href="logout\.aspx"') 'F2 myaccount: riquadro Esci e un pulsante del form di uscita'
    $pw = Invoke-Http '/password.aspx' $s0.Jar
    $sideBtn = [regex]::Match($pw.Body, '<button type="submit" form="ksLogoutForm" class="ks-account-nav-link[^"]*"[^>]*>')
    Check ($sideBtn.Success -and $sideBtn.Value -notmatch 'onclick' -and $pw.Body -notmatch 'href="[^"]*logout\.aspx"') 'F3 barra: Esci e un pulsante del form di uscita, senza onclick ne link GET'
    $lo = Invoke-Http '/logout.aspx' $s0.Jar
    Check ($lo.Status -eq 200 -and $lo.Body -match 'Vuoi uscire dal tuo account' -and $lo.Body -match '<button type="submit" form="ksLogoutForm" class="tf-btn"[^>]*>Esci</button>' -and $lo.Body -notmatch 'Hai effettuato l.uscita') 'F4 logout.aspx collegato: conferma col pulsante del form di uscita'

    # --- G. nessuna uscita senza POST valido ---
    $g = New-SignedIn $true
    foreach ($case in @(@('GET', '/logout.aspx', 200), @('GET', '/logout.aspx?x=%3Cscript%3E', 303), @('GET', '/logout.aspx?redirect=lista_coupon.aspx', 303), @('HEAD', '/logout.aspx', 200), @('HEAD', '/logout.aspx?x=1', 303), @('PUT', '/logout.aspx', 405), @('DELETE', '/logout.aspx?x=1', 405))) {
        # Gli altri metodi li respinge IIS prima di ASP.NET (405, o 411 per una PUT senza corpo): conta che non arrivino alla pagina.
        $r = Invoke-Raw $case[0] $case[1] $g.Jar
        $okStatus = ($r.Status -eq $case[2])
        if ($case[2] -eq 303) { $okStatus = (Test-Clean303 $r) }
        if ($case[2] -eq 405) { $okStatus = ($r.Status -eq 405 -or $r.Status -eq 411) }
        $sc = Get-SetCookie $r.Headers $stayName
        Check ($okStatus -and -not $sc.Found -and (Get-SessionState $g.Jar) -eq 'in' -and (Get-DeviceState $g.Stay) -eq 'in') ('G ' + $case[0] + ' ' + $case[1] + ': ' + $r.Status + ', resta collegato e dispositivo valido')
    }
    # --- P. POST ---
    $other = New-SignedIn $false
    $otherTok = Get-PageToken '/myaccount.aspx' $other.Jar
    foreach ($bad in @(@('senza gettone', 'a=1'), @('gettone sbagliato', (Get-Body 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=')), @('gettone di un altra sessione', (Get-Body $otherTok)))) {
        $r = Invoke-Raw 'POST' '/logout.aspx' $g.Jar $bad[1]
        $sc = Get-SetCookie $r.Headers $stayName
        Check ((Test-Clean303 $r) -and -not $sc.Found -and (Get-SessionState $g.Jar) -eq 'in' -and (Get-DeviceState $g.Stay) -eq 'in') ('P1 POST ' + $bad[0] + ': 303 senza uscita (' + $r.Status + ')')
    }
    Check ((Get-SessionState $other.Jar) -eq 'in') 'P2 l altra sessione resta collegata'
    $v = Invoke-ValidLogout '' ''
    Check (Test-ValidLogout $v) ('P3 POST col gettone del form: ' + (Get-Describe $v))
    $after = Invoke-Http '/logout.aspx' $v.Jar
    Check ($after.Status -eq 200 -and $after.Body -match 'Hai effettuato l.uscita' -and $after.Body -notmatch 'Vuoi uscire') 'P4 dopo l uscita: pagina di uscita effettuata'
    $v = Invoke-ValidLogout '?x=%3Cscript%3E' 'q=%3Cx%20onerror%3D1%3E&__VIEWSTATE=zzz'
    Check (Test-ValidLogout $v) ('P5 POST valido con query e corpo sporchi: ' + (Get-Describe $v))
    # Solo dispositivo ricordato, senza sessione: conferma neutra, poi uscita col gettone della pagina.
    $d = New-SignedIn $true
    $dj = New-StayJar $d.Stay
    $dp = Invoke-Http '/logout.aspx' $dj
    Check ($dp.Status -eq 200 -and $dp.Body -match 'Vuoi scollegare questo dispositivo') 'P6 solo dispositivo: la pagina chiede di scollegarlo'
    $df = Get-LogoutForm $dp.Body
    if ($null -eq $df -or $df.Token -eq '') { throw 'PRECONDIZIONE gettone assente nella conferma del dispositivo' }
    $dr = Invoke-Raw 'POST' '/logout.aspx' $dj (Get-Body $df.Token)
    Check ((Test-Clean303 $dr) -and (Get-DeviceState $d.Stay) -eq 'out') 'P7 solo dispositivo: il POST lo revoca'
    $vj = New-Jar
    $vp = Invoke-Http '/logout.aspx' $vj
    Check ($vp.Status -eq 200 -and $vp.Body -match 'Hai effettuato l.uscita' -and $vp.Body -notmatch 'Vuoi uscire|Vuoi scollegare') 'P8 visitatore anonimo: nessuna conferma'

    # --- B. browser ---
    if (-not $SkipBrowser) {
        . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
        $loginB = {
            Open-KsUrl $b ($base + '/login.aspx')
            Set-KsValue $b '#MainContent_tbUsername' $testUser
            Set-KsValue $b '#MainContent_tbPassword' (Get-Secret)
            Invoke-KsClick $b '#MainContent_btnLogin'
        }
        $pathB = { [string](Invoke-KsJs $b 'location.pathname') }
        $isInB = { Open-KsUrl $b ($base + '/documenti.aspx?t=4'); ((& $pathB) -match '^/documenti\.aspx$') }
        & $loginB
        Check (& $isInB) 'B0 accesso nel browser'
        # Invio in un campo di password.aspx: si invia form1 (pulsante predefinito della pagina), mai il form di uscita.
        Open-KsUrl $b ($base + '/password.aspx')
        $fid = [string](Invoke-KsJs $b '(function(){var e=document.querySelector("#form1 input[type=password]");if(!e){return "";}e.focus();return e.id;})()')
        if ($fid -eq '') { throw 'PRECONDIZIONE campo password non trovato' }
        foreach ($t in @('rawKeyDown', 'char', 'keyUp')) {
            $p = @{ type = $t; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; nativeVirtualKeyCode = 13 }
            if ($t -eq 'char') { $p['text'] = "`r" }
            $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' $p
        }
        Start-Sleep -Seconds 2; Wait-KsLoad $b
        Check ((& $pathB) -notmatch 'logout' -and (& $isInB)) 'B1 Invio in password.aspx: resta collegato'
        # Convalida fallita (Page_ClientValidate), poi Esci della barra.
        Open-KsUrl $b ($base + '/password.aspx')
        Invoke-KsClick $b '#MainContent_btnSalva' -NoWait
        Start-Sleep -Seconds 1
        Invoke-KsClick $b 'button.ks-account-nav-link[form=ksLogoutForm]'
        $txt = [string](Invoke-KsJs $b 'document.body.innerText')
        Check ((& $pathB) -match '^/logout\.aspx$' -and $txt -match 'Hai effettuato l.uscita' -and -not (& $isInB)) 'B2 Esci della barra dopo una convalida fallita: uscito'
        if ($EvidenceDirectory) { New-Item -ItemType Directory -Force -Path $EvidenceDirectory | Out-Null }
        & $loginB
        Open-KsUrl $b ($base + '/myaccount.aspx')
        if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory 'myaccount-tiles.png') -FullPage }
        Invoke-KsClick $b 'button.ks-account-tile[form=ksLogoutForm]'
        Check ((& $pathB) -match '^/logout\.aspx$' -and -not (& $isInB)) 'B3 riquadro Esci di myaccount: uscito'
        & $loginB
        Open-KsUrl $b ($base + '/logout.aspx')
        if ($EvidenceDirectory) { Save-KsScreenshot $b (Join-Path $EvidenceDirectory 'logout-confirm.png') -FullPage }
        Check (& $isInB) 'B4 aprire logout.aspx non fa uscire'
        Open-KsUrl $b ($base + '/logout.aspx')
        Invoke-KsClick $b '.ks-logout button[form=ksLogoutForm]'
        Check ((& $pathB) -match '^/logout\.aspx$' -and -not (& $isInB)) 'B5 conferma di logout.aspx: uscito'
        Stop-KsBrowser $b; $b = $null
    }

    # --- M. mutanti su logout.aspx.vb ---
    if (-not $SkipMutants) {
        $vb = $repoBytes['logout.aspx.vb']
        $mutants = @(
            @{ Code = 'm1 GET che esce'; Bytes = (Mutate $vb '        MyBase.ProcessRequest(context)' "        SignOutNow(context)`r`n        MyBase.ProcessRequest(context)" 'm1'); Kind = 'get' },
            @{ Code = 'm2 POST senza gettone'; Bytes = (Mutate $vb 'If valid Then SignOutNow(context)' 'SignOutNow(context)' 'm2'); Kind = 'bad' },
            @{ Code = 'm3 gettone convalidato'; Bytes = (Mutate $vb 'context.Request.Unvalidated.Form("csrfToken")' 'context.Request.Form("csrfToken")' 'm3'); Kind = 'dirty' },
            @{ Code = 'm4 senza dispositivo'; Bytes = (Mutate $vb '        KeepStoreStaySignedInWeb.SignOut(context)' "        ' tolto" 'm4'); Kind = 'valid' },
            @{ Code = 'm5 sessione non chiusa'; Bytes = (Mutate $vb "                session.Clear()`r`n                session.Abandon()" "                ' tolto" 'm5'); Kind = 'valid' }
        )
        foreach ($m in $mutants) {
            Write-SiteFiles @{ 'logout.aspx.vb' = $m.Bytes }
            $killed = $false
            switch ($m.Kind) {
                'get' { $s = New-SignedIn $false; $r = Invoke-Raw 'GET' '/logout.aspx' $s.Jar; $killed = ($r.Status -eq 200 -and (Get-SessionState $s.Jar) -eq 'out') }
                'bad' { $s = New-SignedIn $false; $r = Invoke-Raw 'POST' '/logout.aspx' $s.Jar 'a=1'; $killed = ((Test-Clean303 $r) -and (Get-SessionState $s.Jar) -eq 'out') }
                'dirty' { $c = Invoke-ValidLogout '' 'q=%3Cx%20onerror%3D1%3E'; $killed = (-not (Test-ValidLogout $c) -and $c.R.Status -ne 303) }
                'valid' { $c = Invoke-ValidLogout '' ''; $killed = ((Test-Clean303 $c.R) -and -not (Test-ValidLogout $c)) }
            }
            if ($killed) { Write-Host ('  ok   mutante ' + $m.Code + ' ucciso per la sua causa') } else { Write-Host ('  FAIL mutante ' + $m.Code); $exit = 1 }
        }
        Write-SiteFiles @{ 'logout.aspx.vb' = $vb }
        $z = Invoke-ValidLogout '' ''
        Check (Test-ValidLogout $z) 'Z1 codice del task rimesso: uscita valida'
    }
} catch {
    Write-Host ('  FAIL ' + $_.Exception.Message); $exit = 1
} finally {
    if ($null -ne $b) { try { Stop-KsBrowser $b } catch { } }
    try { Write-SiteFiles $origBytes } catch { Write-Host ('  ATTENZIONE: ripristino del sito non riuscito: ' + $_.Exception.Message); $exit = 1 }
    Close-LabSite
}
if ($e2e.Count -gt 0) { $exit = 1 }
if ($exit -eq 0) { Write-Host 'LOGOUT_POST_ONLY PASS' } else { Write-Host 'LOGOUT_POST_ONLY FAIL' }
exit $exit
