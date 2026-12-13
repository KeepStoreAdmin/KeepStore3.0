[CmdletBinding()]
param([switch]$SkipLab)

# SOCIAL-CHANNELS-2A - profili social del piede da social_buttons (maschera "Canali social" del gestionale), popup "Seguici su Facebook" e aziende.facebookLink tolti.
# (A) Regole vere (App_Code/KeepStoreFooterSocialPolicy.vb compilato in memoria): solo Abilitato+Piede, elenco chiuso dei canali, nome utente o indirizzo del canale
#     con indirizzo RICOSTRUITO, ordine button_order+id, primo per canale, nome accessibile per canale, codifica HTML.
# (B) Collegamenti nel sorgente: lettura per azienda con cache per database+azienda, 1146/1054 = nessun profilo, nessun residuo del popup o di facebookLink,
#     CSS (a capo, 44 px sotto 1200) e icone SVG pulite per ogni canale ammesso.
# (C) Mutazioni sul meccanismo. (D) LAB: lettura reale con il connettore del sito su una tabella TEMPORANEA (nessun dato reale scritto).
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $root $rel)) -replace "`r`n", "`n") }

$files = @{
    policy = Read-Repo 'App_Code/KeepStoreFooterSocialPolicy.vb'
    loader = Read-Repo 'App_Code/KeepStoreFooterSocial.vb'
    footer = Read-Repo 'Public/ui/controls/SiteFooter.ascx.vb'
    ascx   = Read-Repo 'Public/ui/controls/SiteFooter.ascx'
    master = Read-Repo 'Page.master'
    mvb    = Read-Repo 'Page.master.vb'
    css    = Read-Repo 'Public/assets/keepstore/css/ks-footer-social.css'
    cookie = Read-Repo 'App_Code/KeepStoreCookieCatalog.vb'
}
$keys = @('facebook', 'instagram', 'tiktok', 'youtube', 'linkedin', 'x', 'threads', 'pinterest', 'telegram')

# ---- (A) regole vere ---------------------------------------------------------------------------------------------------------------------
function Compile-Policy([string]$policyText) {
    $probe = @"
Imports System
Imports System.Collections.Generic
Public Class SocialProbe
    Public Function Url(ByVal k As String, ByVal v As String) As String
        Return KeepStoreFooterSocialPolicy.BuildProfileUrl(k, v)
    End Function
    ' righe: id|key|value|enabled|footer|order separate da ;
    Public Function Pick(ByVal spec As String) As String
        Dim rows As New List(Of KeepStoreFooterSocialRow)()
        For Each part As String In spec.Split(New Char() {";"c}, StringSplitOptions.RemoveEmptyEntries)
            Dim f As String() = part.Split("|"c)
            rows.Add(New KeepStoreFooterSocialRow(Integer.Parse(f(0)), f(1), f(2), Integer.Parse(f(3)), Integer.Parse(f(4)), Integer.Parse(f(5))))
        Next
        Dim out As New List(Of String)()
        For Each l As KeepStoreFooterSocialLink In KeepStoreFooterSocialPolicy.SelectLinks(rows)
            out.Add(l.Key & "=" & l.Url & "=" & l.Label)
        Next
        Return String.Join(";", out)
    End Function
    Public Function PickNothing() As Integer
        Return KeepStoreFooterSocialPolicy.SelectLinks(Nothing).Count
    End Function
    Public Function Html(ByVal k As String, ByVal label As String, ByVal u As String) As String
        Dim l As New List(Of KeepStoreFooterSocialLink)()
        l.Add(New KeepStoreFooterSocialLink(k, label, u))
        Return KeepStoreFooterSocialPolicy.BuildListHtml(l)
    End Function
    Public Function HtmlEmpty() As String
        Return KeepStoreFooterSocialPolicy.BuildListHtml(New List(Of KeepStoreFooterSocialLink)()) & "|" & KeepStoreFooterSocialPolicy.BuildListHtml(Nothing)
    End Function
    Public Function Keys() As String
        Return String.Join(",", KeepStoreFooterSocialPolicy.FooterChannelKeys())
    End Function
End Class
"@
    $p = New-Object CodeDom.Compiler.CompilerParameters
    $p.GenerateInMemory = $true
    $p.CompilerOptions = '/optionStrict+ /optionExplicit+'
    @('System.dll', 'System.Core.dll', 'System.Web.dll') | ForEach-Object { [void]$p.ReferencedAssemblies.Add($_) }
    $c = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($policyText, $probe))
    if ($c.Errors.HasErrors) { return $null }
    return [Activator]::CreateInstance($c.CompiledAssembly.GetType('SocialProbe', $true))
}

function Get-BehaviourFailures([string]$policyText) {
    $f = New-Object Collections.Generic.List[string]
    $p = Compile-Policy $policyText
    if ($null -eq $p) { $f.Add('A0 la policy non compila'); return $f }
    if ($p.Keys() -cne ($keys -join ',')) { $f.Add('A1 elenco dei canali ammessi') }
    # indirizzi validi: nome utente (anche con @) o indirizzo del canale, sempre ricostruiti
    $ok = @(
        @('instagram', 'https://www.instagram.com/taikunsrl/', 'https://www.instagram.com/taikunsrl'),
        @('instagram', 'taikunsrl', 'https://www.instagram.com/taikunsrl'), @('instagram', '@taikunsrl', 'https://www.instagram.com/taikunsrl'),
        @('instagram', 'instagram.com/taikun.srl', 'https://www.instagram.com/taikun.srl'), @('instagram', 'http://instagram.com/taikun_srl', 'https://www.instagram.com/taikun_srl'),
        @(' Instagram ', ' taikunsrl ', 'https://www.instagram.com/taikunsrl'),
        @('tiktok', 'https://www.tiktok.com/@taikunsrl', 'https://www.tiktok.com/@taikunsrl'), @('tiktok', '@taikunsrl', 'https://www.tiktok.com/@taikunsrl'), @('tiktok', 'taikunsrl', 'https://www.tiktok.com/@taikunsrl'),
        @('facebook', '1450961561819289', 'https://www.facebook.com/1450961561819289'), @('facebook', 'https://m.facebook.com/alfa.srl', 'https://www.facebook.com/alfa.srl'),
        @('youtube', 'https://www.youtube.com/@alfa-canale', 'https://www.youtube.com/@alfa-canale'), @('youtube', 'alfa_canale', 'https://www.youtube.com/@alfa_canale'),
        @('linkedin', 'https://www.linkedin.com/company/alfa-srl/', 'https://www.linkedin.com/company/alfa-srl'), @('linkedin', 'alfa-srl', 'https://www.linkedin.com/company/alfa-srl'),
        @('x', 'https://twitter.com/alfa_srl', 'https://x.com/alfa_srl'), @('x', '@alfa', 'https://x.com/alfa'),
        @('threads', 'https://www.threads.net/@alfa.srl', 'https://www.threads.com/@alfa.srl'), @('pinterest', 'https://it.pinterest.com/alfasrl/', 'https://www.pinterest.com/alfasrl'),
        @('telegram', 'https://t.me/alfa_srl', 'https://t.me/alfa_srl'), @('telegram', 'alfa_srl', 'https://t.me/alfa_srl'))
    foreach ($c in $ok) { if ($p.Url($c[0], $c[1]) -cne $c[2]) { $f.Add('A2 ' + $c[0] + ' ' + $c[1] + ' -> ' + $p.Url($c[0], $c[1])) } }
    # scartati: canali non ammessi, host estranei, percorsi diversi dal profilo, query, caratteri, nomi senza lettere o con ..
    $bad = @(
        @('link', 'https://www.example.com/'), @('link', 'pagina'), @('link', 'https://www.example.com/pagina'), @('whatsapp', '393331234567'), @('email', 'info@alfa.it'), @('call', '390811234567'), @('sms', '393331234567'), @('viber', 'alfa'), @('messenger', 'alfa'), @('', 'alfa'),
        @('instagram', ''), @('instagram', '   '), @('instagram', '..'), @('instagram', '._.'), @('instagram', 'a..b'), @('instagram', 'a/b'), @('instagram', '/taikunsrl'), @('instagram', 'https://evil.example/taikunsrl'),
        @('instagram', 'https://www.instagram.com.evil.example/x'), @('instagram', 'https://evil.example/instagram.com/x'), @('instagram', 'https://www.instagram.com@evil.example/x'),
        @('instagram', 'https://user:pw@www.instagram.com/x'), @('instagram', 'https://www.instagram.com:8443/x'), @('instagram', 'https://www.instagram.com/p/abc'),
        @('instagram', 'https://www.instagram.com/x?igsh=1'), @('instagram', 'https://www.instagram.com/x#top'), @('instagram', 'https://www.instagram.com/'), @('instagram', 'javascript:alert(1)'),
        @('instagram', 'ftp://www.instagram.com/x'), @('instagram', 'tai kun'), @('instagram', 'taikun"><script>'), @('instagram', ('tai' + [char]13 + [char]10 + 'kun')), @('instagram', ([string][char]0x00E8 + 'taikun')),
        @('instagram', ('a' * 31)), @('instagram', ('https://www.instagram.com/' + ('a' * 260))),
        @('tiktok', 'https://www.tiktok.com/taikunsrl'), @('youtube', 'https://www.youtube.com/watch?v=abc'), @('youtube', 'https://www.youtube.com/channel/UCabc'),
        @('linkedin', 'https://www.linkedin.com/in/mario'), @('linkedin', 'https://www.linkedin.com/company/'), @('x', 'abcdefghijklmnop'), @('facebook', 'https://l.facebook.com/l.php'),
        @('facebook', 'https://www.facebook.com/xxx.it/posts/1'), @('facebook', 'ab'), @('telegram', 'abcd'), @('pinterest', 'https://pin.it/abc'))
    foreach ($c in $bad) { if ($p.Url($c[0], $c[1]) -cne '') { $f.Add('A3 accettato ' + $c[0] + ' ' + $c[1]) } }
    if ($p.Url($null, 'alfa') -cne '' -or $p.Url('instagram', $null) -cne '') { $f.Add('A3 valori assenti') }
    # selezione: solo Abilitato+Piede, ordine button_order poi id, primo per canale, codice indifferente a maiuscole e spazi, etichetta per canale (mai il nome della riga)
    $pick = $p.Pick('5|instagram|https://www.instagram.com/alfa/|1|1|5;2|tiktok|@alfa|1|0|1;3|facebook|123456789|0|1|1;4|youtube|@alfacanale|1|1|2;6|link|https://www.example.com/|1|1|0;7|x|https://evil.example/a|1|1|0;1|Facebook|alfa.srl|1|1|2;8|instagram|seconda|1|1|9;9|telegram|alfa_srl|2|1|9')
    $want = 'facebook=https://www.facebook.com/alfa.srl=Facebook;youtube=https://www.youtube.com/@alfacanale=YouTube;instagram=https://www.instagram.com/alfa=Instagram;telegram=https://t.me/alfa_srl=Telegram'
    if ($pick -cne $want) { $f.Add('A4 selezione: ' + $pick) }
    if ($p.Pick('2|youtube|@b2222|1|1|3;1|youtube|@a1111|1|1|3') -cne 'youtube=https://www.youtube.com/@a1111=YouTube') { $f.Add('A5 spareggio per id') }
    if ($p.Pick('1|instagram|..|1|1|1;2|instagram|buona|1|1|2') -cne 'instagram=https://www.instagram.com/buona=Instagram') { $f.Add('A6 una riga non valida non toglie il canale') }
    if ($p.Pick('1|instagram|alfa|0|0|1') -cne '' -or $p.PickNothing() -ne 0) { $f.Add('A7 nessun profilo') }
    # HTML: collegamento con nome accessibile, icona decorativa, indirizzo codificato; canale estraneo o lista vuota = niente
    $h = $p.Html('instagram', 'Instagram', 'https://www.instagram.com/alfa')
    if ($h -cne '<li><a href="https://www.instagram.com/alfa" rel="noopener noreferrer" aria-label="Instagram"><span class="ks-social-icon ks-social-icon--instagram" aria-hidden="true"></span></a></li>') { $f.Add('A8 html: ' + $h) }
    $e = $p.Html('instagram', 'I"<b>', 'https://www.instagram.com/a"onmouseover="x')
    if ($e -match '"onmouseover|<b>|I"<') { $f.Add('A9 html non codificato') }
    if ($p.Html('evil" onclick="x', 'X', 'https://x.com/a') -cne '' -or $p.HtmlEmpty() -cne '|') { $f.Add('A10 html di un canale estraneo o di una lista vuota') }
    return $f
}

# ---- (B) collegamenti nel sorgente --------------------------------------------------------------------------------------------------------
function Get-SourceFailures($s) {
    $f = New-Object Collections.Generic.List[string]
    $l = $s.loader
    if ($l -notmatch 'WHERE company_id=@companyId ORDER BY button_order, id"') { $f.Add('B1 la query filtra per azienda e ordina') }
    if ($l -notmatch 'CAST\(enabled AS SIGNED\) AS ChannelEnabled' -or $l -notmatch 'CAST\(show_footer AS SIGNED\) AS ChannelFooter') { $f.Add('B2 flag tinyint letti come intero') }
    if ($l -notmatch 'command\.Parameters\.Add\("@companyId", MySqlDbType\.Int32\)\.Value = companyId') { $f.Add('B3 parametro azienda') }
    if ($l -notmatch 'GetOrLoad\(Of ReadOnlyCollection\(Of KeepStoreFooterSocialLink\)\)\(CacheArea, StorefrontSeoTenantContext\.ConfiguredDatabaseScopeKey\(\), companyId, String\.Empty, CacheSeconds,') { $f.Add('B4 cache per database e azienda') }
    if ($l -notmatch 'Private Const CacheArea As String = "FooterSocial"') { $f.Add('B5 area di cache propria') }
    if ($l -notmatch 'Return errorNumber = 1146 OrElse errorNumber = 1054' -or $l -notmatch '(?s)If IsMissingSchema\(ex\.Number\) Then Return New ReadOnlyCollection.*?\n\s+Throw\n') { $f.Add('B6 schema assente = vuoto, altri errori rilanciati') }
    if ($l -notmatch 'Return New ReadOnlyCollection\(Of KeepStoreFooterSocialLink\)\(New List\(Of KeepStoreFooterSocialLink\)\(KeepStoreFooterSocialPolicy\.SelectLinks\(rows\)\)\)') { $f.Add('B7 la lettura passa dalle regole') }
    if ($l -notmatch 'If companyId <= 0 Then Return NoLinks') { $f.Add('B8 senza azienda nessuna lettura') }
    # piede: azienda dell'host, lista scritta solo dalla regola del piede
    if ($s.footer -notmatch 'Dim socialLinks As IList\(Of KeepStoreFooterSocialLink\) = ResolveFooterSocialLinks\(hostCompanyId\)') { $f.Add('B9 profili dell azienda dell host') }
    if ($s.footer -notmatch 'Return KeepStoreFooterSocial\.ForCompany\(hostCompanyId\)') { $f.Add('B10 lettura per l azienda dell host') }
    if ($s.footer -notmatch 'litFooterSocial\.Text = data\.SocialHtml') { $f.Add('B11 lista scritta nel piede') }
    if ($s.ascx -notmatch '<ul id="ulFooterSocial" runat="server" class="social-list ks-footer-social" visible="false"><asp:Literal ID="litFooterSocial" runat="server" EnableViewState="False" /></ul>') { $f.Add('B12 markup della lista') }
    # popup e vecchio campo: nessun residuo
    foreach ($pair in @(@('master', 'PopUpfacebook|LB_CancelFacebook|Seguici su Facebook'), @('mvb', 'PopUpfacebook|LB_CancelFacebook|FacebookLike|facebookLink|MiPiaceFacebook|CreateCookiesLikeFacebook'),
                        @('footer', '(?i)facebook'), @('ascx', '(?i)facebook'), @('cookie', 'FacebookLike|Seguici su Facebook'))) {
        if ($s[$pair[0]] -match $pair[1]) { $f.Add('B13 residuo in ' + $pair[0] + ': ' + $pair[1]) }
    }
    # CSS: foglio collegato, lista a capo, 44 px sotto 1200, una maschera per ogni canale ammesso e nessun altro
    if ($s.master -notmatch '<link rel="stylesheet" href="<%= ThemeManager\.Asset\("css/ks-footer-social\.css"\) & "\?v=[0-9a-z-]+" %>" />') { $f.Add('B14 foglio di stile collegato') }
    if ($s.css -notmatch '(?s)\.ks-footer-social \{\s+flex-wrap: wrap;') { $f.Add('B15 la lista va a capo') }
    if ($s.css -notmatch '(?s)@media \(max-width: 1199\.98px\) \{\s+\.ks-footer-social a \{\s+width: 44px;\s+height: 44px;') { $f.Add('B16 cerchi di 44 px sotto 1200') }
    $masks = @([regex]::Matches($s.css, '\.ks-social-icon--([a-z]+) \{\s+-webkit-mask-image: url\("\.\./\.\./images/social/([a-z]+)\.svg"\);\s+mask-image: url\("\.\./\.\./images/social/([a-z]+)\.svg"\);') | Where-Object { $_.Groups[1].Value -ceq $_.Groups[2].Value -and $_.Groups[2].Value -ceq $_.Groups[3].Value } | ForEach-Object { $_.Groups[1].Value })
    if (($masks -join ',') -cne ($keys -join ',')) { $f.Add('B17 maschere CSS: ' + ($masks -join ',')) }
    return $f
}

function Get-IconFailures {
    $f = New-Object Collections.Generic.List[string]
    foreach ($k in $keys) {
        $path = Join-Path $root ('Public\assets\images\social\' + $k + '.svg')
        if (-not (Test-Path -LiteralPath $path)) { $f.Add('C1 icona mancante: ' + $k); continue }
        $svg = [IO.File]::ReadAllText($path)
        if ($svg -notmatch '^<svg role="img" viewBox="0 0 [0-9]+ 1024|^<svg role="img" viewBox="0 0 24 24"') { $f.Add('C2 icona non SVG semplice: ' + $k) }
        if ($svg -match '(?i)<script|\son[a-z]+=|href=|xlink|<style|foreignObject|url\(') { $f.Add('C3 icona con contenuto attivo: ' + $k) }
    }
    return $f
}

$fails = New-Object Collections.Generic.List[string]
foreach ($x in (Get-BehaviourFailures $files.policy)) { $fails.Add($x) }
foreach ($x in (Get-SourceFailures $files)) { $fails.Add($x) }
foreach ($x in (Get-IconFailures)) { $fails.Add($x) }
if ($fails.Count -gt 0) { $fails | ForEach-Object { Write-Host ('  FAIL ' + $_) }; Write-Host 'FOOTER_SOCIAL FAIL'; exit 1 }

# ---- (C) mutazioni ------------------------------------------------------------------------------------------------------------------------
$behaviourMutants = @(
    @{ Id = 'M1 abilitato ignorato'; Old = 'If row.Enabled = 0 OrElse row.ShowFooter = 0 Then Continue For'; New = 'If row.ShowFooter = 0 Then Continue For' },
    @{ Id = 'M2 piede ignorato'; Old = 'If row.Enabled = 0 OrElse row.ShowFooter = 0 Then Continue For'; New = 'If row.Enabled = 0 Then Continue For' },
    @{ Id = 'M3 host estraneo accettato'; Old = 'If Array.IndexOf(channel.Hosts, host) < 0 Then Return String.Empty'; New = '' },
    @{ Id = 'M4 query accettata'; Old = ' OrElse target.Query.Length > 0 OrElse target.Fragment.Length > 0'; New = '' },
    @{ Id = 'M5 percorso diverso dal profilo'; Old = 'If segments.Count <> expected Then Return String.Empty'; New = 'If segments.Count < expected Then Return String.Empty' },
    @{ Id = 'M6 nome con ..'; Old = ' OrElse name.Contains("..")'; New = '' },
    @{ Id = 'M7 canale libero ammesso'; Old = '        d.Add("telegram",'; New = '        d.Add("link", New Channel("Link", "^.+\z", New String() {"www.example.com"}, "", False, "https://www.example.com/"))
        d.Add("telegram",' },
    @{ Id = 'M8 nessun ordinamento'; Old = '        sorted.Sort('; New = '        If False Then sorted.Sort(' },
    @{ Id = 'M9 doppioni'; Old = 'OrElse seen.Contains(key) Then Continue For'; New = 'Then Continue For' },
    @{ Id = 'M10 indirizzo non codificato'; Old = 'sb.Append("<li><a href=""").Append(HttpUtility.HtmlAttributeEncode(link.Url))'; New = 'sb.Append("<li><a href=""").Append(link.Url)' },
    @{ Id = 'M11 valore originale usato'; Old = '        Return Channels(If(key, String.Empty).Trim().ToLowerInvariant()).UrlStart & name'; New = '        If If(value, String.Empty).StartsWith("http", StringComparison.OrdinalIgnoreCase) Then Return value.Trim()
        Return Channels(If(key, String.Empty).Trim().ToLowerInvariant()).UrlStart & name' }
)
$sourceMutants = @(
    @{ Id = 'S1 filtro azienda tolto'; File = 'loader'; Old = 'WHERE company_id=@companyId ORDER BY'; New = 'ORDER BY' },
    @{ Id = 'S2 database tolto dalla chiave'; File = 'loader'; Old = 'StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), companyId'; New = '"db", companyId' },
    @{ Id = 'S3 errore qualsiasi = vuoto memorizzato'; File = 'loader'; Old = '            If IsMissingSchema(ex.Number) Then Return New ReadOnlyCollection(Of KeepStoreFooterSocialLink)(New List(Of KeepStoreFooterSocialLink)())
            Throw'; New = '            Return New ReadOnlyCollection(Of KeepStoreFooterSocialLink)(New List(Of KeepStoreFooterSocialLink)())' },
    @{ Id = 'S4 1054 non riconosciuto'; File = 'loader'; Old = 'Return errorNumber = 1146 OrElse errorNumber = 1054'; New = 'Return errorNumber = 1146' },
    @{ Id = 'S5 caricatore staccato dal piede'; File = 'footer'; Old = 'litFooterSocial.Text = data.SocialHtml'; New = 'litFooterSocial.Text = String.Empty' },
    @{ Id = 'S6 azienda della sessione'; File = 'footer'; Old = 'ResolveFooterSocialLinks(hostCompanyId)'; New = 'ResolveFooterSocialLinks(SessionCompanyId())' },
    @{ Id = 'S7 popup che ritorna'; File = 'master'; Old = '        <div id="wrapper">'; New = '        <asp:Panel ID="PopUpfacebook" runat="server" Visible="False"></asp:Panel>
        <div id="wrapper">' },
    @{ Id = 'S8 campo vecchio che ritorna'; File = 'mvb'; Old = 'statistiche_visite, Icona_web, '; New = 'statistiche_visite, facebookLink, Icona_web, ' },
    @{ Id = 'S9 niente a capo'; File = 'css'; Old = '  flex-wrap: wrap;'; New = '  flex-wrap: nowrap;' },
    @{ Id = 'S10 cerchi piccoli'; File = 'css'; Old = '    width: 44px;'; New = '    width: 35px;' }
)
$bad = 0
foreach ($mu in $behaviourMutants) {
    $old = $mu.Old -replace "`r`n", "`n"; $new = $mu.New -replace "`r`n", "`n"
    if (-not $files.policy.Contains($old)) { Write-Host ('  MUTANT_NOT_APPLICABLE ' + $mu.Id); $bad++; continue }
    if (@(Get-BehaviourFailures ($files.policy.Replace($old, $new))).Count -eq 0) { Write-Host ('  MUTANT_SURVIVED ' + $mu.Id); $bad++ }
}
foreach ($mu in $sourceMutants) {
    $old = $mu.Old -replace "`r`n", "`n"; $new = $mu.New -replace "`r`n", "`n"
    if (-not $files[$mu.File].Contains($old)) { Write-Host ('  MUTANT_NOT_APPLICABLE ' + $mu.Id); $bad++; continue }
    $copy = $files.Clone(); $copy[$mu.File] = $files[$mu.File].Replace($old, $new)
    if (@(Get-SourceFailures $copy).Count -eq 0) { Write-Host ('  MUTANT_SURVIVED ' + $mu.Id); $bad++ }
}
if ($bad -gt 0) { Write-Host 'FOOTER_SOCIAL FAIL (mutanti)'; exit 1 }

# ---- (D) LAB: lettura reale su tabella temporanea -----------------------------------------------------------------------------------------
$labNote = 'LAB saltato'
if (-not $SkipLab) {
    $credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $bin = Join-Path $root 'Bin'
    $labUp = $false
    try { $t = New-Object Net.Sockets.TcpClient; $t.Connect('127.0.0.1', 13317); $labUp = $t.Connected; $t.Close() } catch { $labUp = $false }
    if (-not ((Test-Path -LiteralPath $credFile) -and (Test-Path -LiteralPath $vbc) -and $labUp -and (Test-Path -LiteralPath (Join-Path $bin 'MySql.Data.dll')))) {
        $labNote = 'LAB non disponibile su questa macchina: parte (D) NON ESEGUITA'
    } else {
        $work = Join-Path $env:TEMP ('ks-footersocial-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $work | Out-Null
        try {
            foreach ($dep in 'MySql.Data.dll', 'Google.Protobuf.dll', 'BouncyCastle.Cryptography.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll') {
                if (Test-Path -LiteralPath (Join-Path $bin $dep)) { Copy-Item -LiteralPath (Join-Path $bin $dep) -Destination $work -Force }
            }
            $cfg = '<?xml version="1.0" encoding="utf-8"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' +
                '<dependentAssembly><assemblyIdentity name="System.Threading.Tasks.Extensions" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.2.4.0" newVersion="4.2.4.0"/></dependentAssembly>' +
                '<dependentAssembly><assemblyIdentity name="System.Buffers" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
                '<dependentAssembly><assemblyIdentity name="System.Memory" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>' +
                '<dependentAssembly><assemblyIdentity name="System.Runtime.CompilerServices.Unsafe" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-6.0.3.0" newVersion="6.0.3.0"/></dependentAssembly>' +
                '<dependentAssembly><assemblyIdentity name="System.Numerics.Vectors" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.1.6.0" newVersion="4.1.6.0"/></dependentAssembly>' +
                '</assemblyBinding></runtime></configuration>'
            $exe = Join-Path $work 'FooterSocialLabHarness.exe'
            [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
            $ref = '/reference:' + (Join-Path $bin 'MySql.Data.dll')
            $build = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ /out:$exe $ref /reference:System.dll /reference:System.Data.dll /reference:System.Web.dll /reference:System.Configuration.dll /reference:System.Core.dll (Join-Path $root 'Tools\FooterSocialLabHarness.vb') (Join-Path $root 'App_Code\KeepStoreFooterSocial.vb') (Join-Path $root 'App_Code\KeepStoreFooterSocialPolicy.vb') 2>&1
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { $build | ForEach-Object { Write-Host ('  ' + $_) }; Write-Host 'FOOTER_SOCIAL FAIL (harness LAB non compila)'; exit 1 }
            $cred = Import-Clixml -LiteralPath $credFile
            $plain = $cred.GetNetworkCredential().Password
            $info = New-Object Diagnostics.ProcessStartInfo
            $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
            $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
            $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
            $proc = [Diagnostics.Process]::Start($info)
            $stdout = $proc.StandardOutput.ReadToEnd(); $stderr = $proc.StandardError.ReadToEnd(); $proc.WaitForExit()
            if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>'); $stderr = $stderr.Replace($plain, '<hidden>') }
            $plain = $null; $cred = $null
            $summary = @($stdout -split "`r?`n" | Where-Object { $_ -match '^FOOTER_SOCIAL_LAB ' }) | Select-Object -Last 1
            if ($proc.ExitCode -ne 0 -or $summary -notmatch 'FAIL=0$') {
                @($stdout -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|FOOTER_SOCIAL_LAB)' }) | ForEach-Object { Write-Host ('  ' + $_) }
                if ($stderr.Trim()) { Write-Host ('  stderr: ' + $stderr.Trim()) }
                Write-Host 'FOOTER_SOCIAL FAIL (LAB)'; exit 1
            }
            $labNote = $summary
        } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
Write-Host ('FOOTER_SOCIAL PASS (' + ($behaviourMutants.Count + $sourceMutants.Count) + ' mutanti; ' + $labNote + ')')
exit 0
