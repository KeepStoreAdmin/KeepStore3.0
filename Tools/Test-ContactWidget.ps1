[CmdletBinding()]
param([switch]$SkipLab)

# SOCIAL-CHANNELS-2B - pulsante di contatto fisso con piu canali e canale della scheda articolo, dalla maschera "Canali social" del gestionale
# (social_buttons: Abilitato, Pulsante, Scheda, Ordine, Testo; social_buttons_rules: regola, invito, colore, posizione, messaggio, orari, telefono/computer).
# (A) Regole vere (App_Code/KeepStoreContactWidgetPolicy.vb compilato in memoria con i validatori che usa): canali ammessi, controlli per canale,
#     selezioni indipendenti del pulsante e della scheda, doppioni esclusi, colore con contrasto, schema vecchio, HTML codificato.
# (B) Collegamenti nel sorgente: lettore per azienda con cache per database+azienda, 1146 = niente, 1054 = lettura di oggi; master e scheda.
# (C) Mutazioni sul meccanismo. (D) LAB: lettura reale con il connettore del sito su tabelle TEMPORANEE (nessun dato reale scritto).
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) {
    $path = Join-Path $root $rel
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}

$files = @{
    policy  = Read-Repo 'App_Code/KeepStoreContactWidgetPolicy.vb'
    loader  = Read-Repo 'App_Code/KeepStoreContactWidget.vb'
    share   = Read-Repo 'App_Code/KeepStoreShareLinks.vb'
    links   = Read-Repo 'App_Code/KeepStoreContactLinks.vb'
    social  = Read-Repo 'App_Code/KeepStoreFooterSocialPolicy.vb'
    master  = Read-Repo 'Page.master'
    mvb     = Read-Repo 'Page.master.vb'
    pdp     = Read-Repo 'articolo.aspx.vb'
    css     = Read-Repo 'Public/assets/keepstore/css/ks-contact-menu.css'
}

# ---- (A) regole vere ---------------------------------------------------------------------------------------------------------------------
function Compile-Policy([string]$policyText) {
    if ($policyText -eq '') { return $null }
    $probe = @"
Imports System
Imports System.Collections.Generic
Public Class ContactProbe
    ' righe: id|key|value|widget|product|order|label separate da ;   regole: enabled|cta|color|pos|welcome|hours|mob|desk oppure -
    Private Shared Function Rows(ByVal spec As String) As List(Of KeepStoreContactRow)
        Dim list As New List(Of KeepStoreContactRow)()
        For Each part As String In spec.Split(New Char() {";"c}, StringSplitOptions.RemoveEmptyEntries)
            Dim f As String() = part.Split("|"c)
            list.Add(New KeepStoreContactRow(Integer.Parse(f(0)), f(1), f(2), Integer.Parse(f(3)), Integer.Parse(f(4)), Integer.Parse(f(5)), f(6)))
        Next
        Return list
    End Function
    Private Shared Function Rules(ByVal spec As String) As KeepStoreContactRules
        If spec = "-" Then Return Nothing
        Dim f As String() = spec.Split("|"c)
        Return New KeepStoreContactRules(Integer.Parse(f(0)), f(1), f(2), f(3), f(4), f(5), Integer.Parse(f(6)), Integer.Parse(f(7)))
    End Function
    Private Shared Function Describe(ByVal m As KeepStoreContactModel) As String
        Dim w As New List(Of String)()
        For Each i As KeepStoreContactItem In m.WidgetItems
            w.Add(i.Key & ":" & i.Target & ":" & i.Label)
        Next
        Dim p As String = If(m.ProductChannel Is Nothing, "-", m.ProductChannel.Key & ":" & m.ProductChannel.Target)
        Return "W=" & String.Join(",", w) & " P=" & p & " C=" & m.CallToAction & " H=" & m.OpeningHours & " S=" & m.Position & " K=" & m.ButtonColor &
               " M=" & m.WelcomeMessage & " V=" & If(m.ShowOnMobile, "1", "0") & If(m.ShowOnDesktop, "1", "0") & " ONE=" & If(m.IsSingleWhatsApp, "1", "0")
    End Function
    Public Function Build(ByVal rowSpec As String, ByVal ruleSpec As String) As String
        Return Describe(KeepStoreContactWidgetPolicy.Build(Rows(rowSpec), Rules(ruleSpec)))
    End Function
    Public Function BuildNothing() As String
        Return Describe(KeepStoreContactWidgetPolicy.Build(Nothing, Nothing))
    End Function
    Public Function Menu(ByVal rowSpec As String, ByVal ruleSpec As String) As String
        Return KeepStoreContactWidgetPolicy.MenuHtml(KeepStoreContactWidgetPolicy.Build(Rows(rowSpec), Rules(ruleSpec)), "www.alfa.it")
    End Function
    Public Function Classes(ByVal rowSpec As String, ByVal ruleSpec As String) As String
        Dim m As KeepStoreContactModel = KeepStoreContactWidgetPolicy.Build(Rows(rowSpec), Rules(ruleSpec))
        Return KeepStoreContactWidgetPolicy.ExtraClasses(m) & "|" & KeepStoreContactWidgetPolicy.ColorStyle(m)
    End Function
    Public Function Legacy(ByVal number As String, ByVal enabled As Boolean) As String
        Return Describe(KeepStoreContactWidgetPolicy.FromLegacy(New ContactChannel(number, enabled, "Chatta", "left")))
    End Function
    Public Function LegacyNone() As String
        Return Describe(KeepStoreContactWidgetPolicy.FromLegacy(ContactChannel.None)) & "|" & Describe(KeepStoreContactWidgetPolicy.FromLegacy(Nothing))
    End Function
    Public Function Target(ByVal k As String, ByVal v As String) As String
        Return KeepStoreContactWidgetPolicy.NormalizeTarget(k, v)
    End Function
    Public Function Color(ByVal v As String) As String
        Return KeepStoreContactWidgetPolicy.UsableColor(v)
    End Function
    Public Function Href(ByVal k As String, ByVal t As String, ByVal welcome As String) As String
        Return KeepStoreContactWidgetPolicy.WidgetHref(New KeepStoreContactItem(k, "x", t), welcome, "www.alfa.it")
    End Function
    Public Function Keys() As String
        Return String.Join(",", KeepStoreContactWidgetPolicy.WidgetChannelKeys())
    End Function
End Class
"@
    $p = New-Object CodeDom.Compiler.CompilerParameters
    $p.GenerateInMemory = $true
    $p.CompilerOptions = '/optionStrict+ /optionExplicit+'
    @('System.dll', 'System.Core.dll', 'System.Web.dll') | ForEach-Object { [void]$p.ReferencedAssemblies.Add($_) }
    $c = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($policyText, $files.share, $files.links, $files.social, $probe))
    if ($c.Errors.HasErrors) { return $null }
    return [Activator]::CreateInstance($c.CompiledAssembly.GetType('ContactProbe', $true))
}

$on = '1|Scrivici|#128C7E|right|||1|1'
function Get-BehaviourFailures([string]$policyText) {
    $f = New-Object Collections.Generic.List[string]
    $p = Compile-Policy $policyText
    if ($null -eq $p) { $f.Add('A0 la policy non compila'); return $f }
    if ($p.Keys() -cne 'whatsapp,telegram,facebook,call,email') { $f.Add('A1 canali del pulsante: ' + $p.Keys()) }
    # controlli per canale: WhatsApp internazionale, telefono con il validatore del sito, e-mail semplice, Telegram/Messenger con le regole del piede
    $t = @(
        @('whatsapp', '+39 333 1234567', '393331234567'), @('whatsapp', '3331234567', ''), @('whatsapp', '0039333123', ''),
        @('call', '081 123 4567', 'tel:0811234567'), @('call', '+39 081 1234567', 'tel:+390811234567'), @('call', 'dalle 9 alle 18', ''), @('call', '081/123 - 333/444', ''),
        @('email', 'info@alfa.it', 'info@alfa.it'), @('email', 'info@alfa', ''), @('email', 'a@b.it?bcc=x@y.it', ''),
        @('telegram', 'https://t.me/alfa_srl', 'alfa_srl'), @('telegram', '@alfa_srl', 'alfa_srl'), @('telegram', 'abc', ''),
        @('facebook', '1450961561819289', '1450961561819289'), @('facebook', 'https://www.facebook.com/alfa.srl', 'alfa.srl'), @('facebook', 'https://evil.example/alfa', ''),
        @('instagram', 'alfa', ''), @('sms', '393331234567', ''), @('link', 'https://www.alfa.it', ''), @('threads', 'alfa', ''))
    foreach ($c in $t) { if ($p.Target($c[0], $c[1]) -cne $c[2]) { $f.Add('A2 ' + $c[0] + ' ' + $c[1] + ' -> ' + $p.Target($c[0], $c[1])) } }
    # selezione: pulsante = Pulsante=1 dei canali ammessi validi per ordine (poi id); scheda = primo Scheda=1 fra WhatsApp ed e-mail, indipendente dal pulsante
    $rows = '1|whatsapp|+39 333 1234567|1|1|2|;2|telegram|alfa_srl|1|0|1|Telegram assistenza;3|email|info@alfa.it|0|1|3|;4|instagram|alfa|1|0|0|;5|call|ufficio|1|0|4|;6|facebook|alfa.srl|0|0|0|'
    $want = 'W=telegram:alfa_srl:Telegram assistenza,whatsapp:393331234567:WhatsApp P=whatsapp:393331234567 C=Scrivici H= S=right K=#128C7E M= V=11 ONE=0'
    if ($p.Build($rows, $on) -cne $want) { $f.Add('A3 selezione: ' + $p.Build($rows, $on)) }
    foreach ($r in @('-', '0|x|#128C7E|left|||1|1', '1|x|#128C7E|left|||0|0')) {
        if ($p.Build($rows, $r) -notmatch '^W= P=whatsapp:393331234567 ') { $f.Add('A4 regola spenta: niente pulsante, la scheda resta (' + $r + '): ' + $p.Build($rows, $r)) }
    }
    if ($p.Build('1|whatsapp|393331234567|1|0|1|;2|email|info@alfa.it|0|1|2|', $on) -notmatch ' P=email:info@alfa.it ') { $f.Add('A5 la scheda segue la spunta Scheda, non Pulsante') }
    if ($p.Build('1|whatsapp|393331234567|1|1|1|;2|WhatsApp|393339999999|1|1|2|;3|email|info@alfa.it|1|1|3|', $on) -cne 'W=email:info@alfa.it:E-mail P=email:info@alfa.it C=Scrivici H= S=right K=#128C7E M= V=11 ONE=0') { $f.Add('A6 codice doppio = canale escluso ovunque') }
    if ($p.Build('1|telegram|alfa_srl|1|1|1|', $on) -notmatch ' P=- ') { $f.Add('A7 la scheda usa solo canali che portano il testo') }
    if ($p.Build('9|email|b@alfa.it|1|1|1|;3|email2|a@alfa.it|1|1|1|;2|call|0811234567|1|0|1|;1|telegram|alfa_srl|1|0|1|', $on) -notmatch '^W=telegram:alfa_srl:Telegram,call:tel:0811234567:Telefono,email:b@alfa.it:E-mail ') { $f.Add('A8 spareggio per id: ' + $p.Build('9|email|b@alfa.it|1|1|1|;3|email2|a@alfa.it|1|1|1|;2|call|0811234567|1|0|1|;1|telegram|alfa_srl|1|0|1|', $on)) }
    if ($p.Build('1| WhatsApp |393331234567|1|0|1|', $on) -notmatch '^W=whatsapp:393331234567:WhatsApp P=- .* ONE=1$') { $f.Add('A9 codice con maiuscole e spazi; un solo WhatsApp = collegamento diretto') }
    if ($p.Build('1|whatsapp|393331234567|1|0|1|', '1||#128C7E|right||Lun-Ven 9-18|1|1') -notmatch 'H=Lun-Ven 9-18 .* ONE=0$') { $f.Add('A10 orari: pannello anche con un solo canale') }
    if ($p.Build('1|email|info@alfa.it|1|0|1|', $on) -notmatch 'ONE=0$') { $f.Add('A10 un solo canale non WhatsApp = pannello') }
    $colors = @(@('#E74339', '#E74339'), @('#ff6550', ''), @('#128c7e', '#128C7E'), @('red', ''), @('#FFF', ''), @('#000000', '#000000'), @(' #E74339 ', '#E74339'), @('#E74339;x', ''), @('', ''))
    foreach ($c in $colors) { if ($p.Color($c[0]) -cne $c[1]) { $f.Add('A11 colore ' + $c[0] + ' -> ' + $p.Color($c[0])) } }
    if ($p.Build('1|whatsapp|393331234567|1|0|1|', '1|x|#128C7E|LEFT|||1|1') -notmatch ' S=left ' -or $p.Build('1|whatsapp|393331234567|1|0|1|', '1|x|#128C7E|sopra|||1|1') -notmatch ' S=right ') { $f.Add('A12 posizione') }
    $long = $p.Build('1|whatsapp|393331234567|1|0|1|', ('1|  Ciao' + [char]10 + 'a tutti  ' + ('c' * 100) + '|#128C7E|right|Buongiorno' + [char]13 + 'vorrei|' + ('h' * 200) + '|1|1'))
    if ($long -notmatch (' C=Ciao a tutti c{67} H=h{120} ') -or $long -notmatch ' M=Buongiorno vorrei ') { $f.Add('A13 testi su una riga e tagliati: ' + $long) }
    if ($p.Build('1|whatsapp|393331234567|1|0|1|', '1|x|#128C7E|right|||0|1') -notmatch ' V=01 ' -or $p.Classes('1|whatsapp|393331234567|1|0|1|', '1|x|#E74339|left|||0|1') -cne ' ks-wa-contact--left ks-contact--hide-mobile ks-contact--colored|--ks-contact-color:#E74339') { $f.Add('A14 classi e colore') }
    if ($p.Classes('1|whatsapp|393331234567|1|0|1|', '1|x|#FF6550|right|||1|0') -cne ' ks-contact--hide-desktop|') { $f.Add('A14 colore senza contrasto = verde di oggi') }
    # schema vecchio (1054): il comportamento di oggi, solo WhatsApp
    if ($p.Legacy('393331234567', $true) -cne 'W=whatsapp:393331234567:WhatsApp P=whatsapp:393331234567 C=Chatta H= S=left K= M= V=11 ONE=1') { $f.Add('A15 schema vecchio, regola attiva: ' + $p.Legacy('393331234567', $true)) }
    if ($p.Legacy('393331234567', $false) -notmatch '^W= P=whatsapp:393331234567 ') { $f.Add('A15 schema vecchio, regola spenta: la scheda resta') }
    if ($p.LegacyNone() -cne ($p.BuildNothing() + '|' + $p.BuildNothing()) -or $p.BuildNothing() -notmatch '^W= P=- ') { $f.Add('A15 nessun canale') }
    # indirizzi: WhatsApp con il messaggio iniziale o quello di oggi, Telegram, Messenger, telefono, e-mail con l'oggetto del sito
    $h = @(
        @('whatsapp', '393331234567', 'Ciao', 'https://wa.me/393331234567?text=Ciao'),
        @('whatsapp', '393331234567', '', 'https://wa.me/393331234567?text=Buongiorno%2C%20vi%20scrivo%20dal%20sito%20www.alfa.it'),
        @('telegram', 'alfa_srl', '', 'https://t.me/alfa_srl'), @('facebook', 'alfa.srl', '', 'https://m.me/alfa.srl'),
        @('call', 'tel:0811234567', '', 'tel:0811234567'), @('email', 'info@alfa.it', 'Ciao', 'mailto:info@alfa.it?subject=Buongiorno%2C%20vi%20scrivo%20dal%20sito%20www.alfa.it&body='),
        @('instagram', 'alfa', '', ''))
    foreach ($c in $h) { if ($p.Href($c[0], $c[1], $c[2]) -cne $c[3]) { $f.Add('A16 indirizzo ' + $c[0] + ' -> ' + $p.Href($c[0], $c[1], $c[2])) } }
    # pannello: details sul contenitore fisso, titolo e orari codificati, nuova scheda solo per https
    $m = $p.Menu('1|whatsapp|393331234567|1|0|2|;2|telegram|alfa_srl|1|0|1|Tele<b>"gram;3|call|0811234567|1|0|3|;4|email|info@alfa.it|1|0|4|', '1|Chiedi a <noi>|#E74339|left||Lun<script>|1|1')
    if ($m -notmatch '^<details class="ks-wa-contact ks-contact-menu ks-wa-contact--left ks-contact--colored" style="--ks-contact-color:#E74339" data-ks-contact-menu><summary class="ks-contact-menu__toggle">') { $f.Add('A17 contenitore del pannello: ' + $m.Substring(0, [Math]::Min(200, $m.Length))) }
    if ($m -notmatch '<span class="visually-hidden">Chiedi a &lt;noi&gt;</span></summary>' -or $m -notmatch '<p class="ks-contact-menu__hours">Lun&lt;script&gt;</p>') { $f.Add('A17 testi codificati') }
    if ($m -match '<b>|<script>|<noi>|"gram') { $f.Add('A17 HTML non codificato') }
    if ($m -notmatch '<a class="ks-contact-menu__link" href="https://t\.me/alfa_srl" target="_blank" rel="noopener noreferrer"><span class="ks-contact-icon ks-contact-icon--telegram" aria-hidden="true"></span><span>Tele&lt;b&gt;&quot;gram</span></a>') { $f.Add('A17 voce Telegram') }
    if ($m -notmatch '<a class="ks-contact-menu__link" href="tel:0811234567"><span' -or $m -notmatch '<a class="ks-contact-menu__link" href="mailto:info@alfa\.it\?subject=[^"]*"><span') { $f.Add('A17 telefono ed e-mail nella stessa scheda') }
    $order = @([regex]::Matches($m, 'ks-contact-icon--([a-z]+)" aria-hidden="true"></span><span>') | ForEach-Object { $_.Groups[1].Value }) -join ','
    if ($order -cne 'telegram,whatsapp,phone,email') { $f.Add('A17 ordine delle voci: ' + $order) }
    if ($p.Menu('1|instagram|alfa|1|0|1|', $on) -cne '' -or $p.Menu('1|whatsapp|393331234567|1|0|1|', '-') -cne '') { $f.Add('A18 nessun canale = nessun pannello') }
    return $f
}

# ---- (B) collegamenti nel sorgente --------------------------------------------------------------------------------------------------------
function Get-SourceFailures($s) {
    $f = New-Object Collections.Generic.List[string]
    $l = $s.loader
    if ($l -eq '') { $f.Add('B0 lettore assente'); return $f }
    if ($l -notmatch 'FROM social_buttons b WHERE b\.company_id=@companyId AND b\.enabled=1"' -or $l -notmatch 'FROM social_buttons_rules r WHERE r\.company_id=@companyId"') { $f.Add('B1 query filtrate per azienda e righe abilitate') }
    foreach ($col in 'b.show_widget', 'b.show_product', 'r.enabled', 'r.showOnMobile', 'r.showOnDesktop') { if ($l -notmatch ('CAST\(COALESCE\(' + [regex]::Escape($col) + ',[01]\) AS SIGNED\)')) { $f.Add('B2 tinyint letto come intero: ' + $col) } }
    if (@([regex]::Matches($l, 'command\.Parameters\.Add\("@companyId", MySqlDbType\.Int32\)\.Value = companyId')).Count -ne 2) { $f.Add('B3 parametro azienda in entrambe le query') }
    if ($l -notmatch 'GetOrLoad\(Of KeepStoreContactModel\)\(CacheArea, StorefrontSeoTenantContext\.ConfiguredDatabaseScopeKey\(\), companyId, String\.Empty, CacheSeconds,' -or $l -notmatch 'Private Const CacheArea As String = "ContactWidget"') { $f.Add('B4 cache propria per database e azienda') }
    if ($l -notmatch '(?s)If ex\.Number = 1146 Then Return KeepStoreContactModel\.None\s+If ex\.Number = 1054 Then Return KeepStoreContactWidgetPolicy\.FromLegacy\(KeepStoreContactChannels\.ReadChannel\(connection, companyId\)\)\s+Throw') { $f.Add('B5 1146 = niente, 1054 = lettura di oggi, altri errori rilanciati') }
    if ($l -notmatch 'Return KeepStoreContactWidgetPolicy\.Build\(rows, If\(rules\.Count = 1, rules\(0\), Nothing\)\)') { $f.Add('B6 regole uniche, scelta nel modulo puro') }
    if ($l -match '(?i)\b(INSERT|UPDATE|DELETE|CREATE|ALTER|DROP)\b' -or $l -match 'Session|HttpContext\.Current|QueryString') { $f.Add('B7 lettore che scrive o guarda la richiesta') }
    # master: stessa funzione, azienda dall'host, mai nel checkout, collegamento singolo o pannello, lato per il widget di Google
    $bw = [regex]::Match($s.mvb, '(?s)Private Sub BindWhatsAppContact\(\).*?\n    End Sub').Value
    if ($bw -notmatch 'KeepStoreContactWidget\.ForCompany\(tenant\.CompanyId\)' -or $bw -notmatch 'StorefrontSeoTenantContext\.Resolve\(HttpContext\.Current\)') { $f.Add('B8 canali dell azienda dell host') }
    if ($bw -notmatch 'If IsCheckoutFlowPath\(CurrentScriptPathLower\(\)\) Then Return' -or $bw -notmatch '(?s)litContactMenu\.Text = String\.Empty\s+If IsCheckoutFlowPath') { $f.Add('B9 niente pulsante nel checkout') }
    if ($bw -notmatch 'If model Is Nothing OrElse model\.WidgetItems\.Count = 0 Then Return' -or $bw -notmatch 'If model\.IsSingleWhatsApp Then') { $f.Add('B10 collegamento singolo solo per un WhatsApp') }
    if ($bw -notmatch 'litContactMenu\.Text = menu & KeepStoreContactWidgetPolicy\.MenuScript') { $f.Add('B11 pannello scritto nel master') }
    if ($bw -notmatch '_contactWidgetOnLeft = \(model\.Position = "left"\)' -or $s.mvb -notmatch 'Dim whatsAppOnLeft As Boolean = _contactWidgetOnLeft') { $f.Add('B12 widget di Google dall altra parte del pulsante') }
    if ($s.master -notmatch '</asp:HyperLink>\n        <asp:Literal ID="litContactMenu" runat="server" EnableViewState="false" />') { $f.Add('B13 segnaposto del pannello') }
    if ($s.master -notmatch '<link rel="stylesheet" href="<%= ThemeManager\.Asset\("css/ks-contact-menu\.css"\) & "\?v=[0-9a-z-]+" %>" />') { $f.Add('B14 foglio di stile collegato') }
    if ($s.mvb -match 'social_buttons') { $f.Add('B15 il master non nomina la tabella') }
    # scheda: canale della scheda, testo nel messaggio o nell'e-mail, ripieghi di oggi
    if ($s.pdp -notmatch 'channel = KeepStoreContactWidget\.ForCompany\(tenant\.CompanyId\)\.ProductChannel') { $f.Add('B16 scheda: canale della spunta Scheda') }
    if ($s.pdp -notmatch 'ProductChannelHref\(channel, "Richiesta informazioni: " & productName, infoMessage\)' -or $s.pdp -notmatch 'notifyHref = ProductChannelHref\(channel, "Richiesta di avviso: " & productName, notifyMessage\)') { $f.Add('B17 scheda: messaggi dell articolo') }
    if ($s.pdp -notmatch 'If channel\.Key = "whatsapp" Then Return KeepStoreShareLinks\.WhatsAppChatUrl\(channel\.Target, message\)' -or $s.pdp -notmatch 'If channel\.Key = "email" Then Return KeepStoreShareLinks\.MailShareHref\(channel\.Target, subject, message\)') { $f.Add('B18 scheda: WhatsApp o e-mail') }
    if ($s.pdp -notmatch 'lnkToolInfo\.NavigateUrl = ResolveUrl\("~/Contattaci\.aspx"\)' -or $s.pdp -notmatch 'notifyHref = KeepStoreShareLinks\.MailShareHref\(supportEmail, ') { $f.Add('B19 scheda: ripieghi di oggi') }
    # CSS: colore solo sul cerchio, telefono/computer a 992, pannello limitato e scorrevole, nessuna ridefinizione di posizione e livello
    if ($s.css -notmatch '\.ks-wa-contact\.ks-contact--colored \{\s+background: var\(--ks-contact-color, #128C7E\);') { $f.Add('B20 colore sul cerchio') }
    if ($s.css -notmatch '@media \(max-width: 991\.98px\) \{\s+\.ks-wa-contact\.ks-contact--hide-mobile \{ display: none !important; \}' -or $s.css -notmatch '@media \(min-width: 992px\) \{\s+\.ks-wa-contact\.ks-contact--hide-desktop \{ display: none !important; \}') { $f.Add('B21 telefono e computer') }
    if ($s.css -notmatch '(?s)\.ks-contact-menu__panel \{[^}]*max-height: min\(60vh, 360px\);[^}]*overflow-y: auto;[^}]*background: #fff;') { $f.Add('B22 pannello limitato, scorrevole, su bianco') }
    if ($s.css -match '(?m)^\s*(z-index|position: fixed|bottom: calc\(24px)') { $f.Add('B23 posizione o livello ridefiniti') }
    if ($s.css -notmatch '(?s)\.ks-contact-menu__link \{[^}]*min-height: 44px;') { $f.Add('B24 voci da 44 px') }
    foreach ($i in 'chat', 'whatsapp', 'telegram', 'messenger', 'phone', 'email') { if ($s.css -notmatch ('\.ks-contact-icon--' + $i + ' \{ -webkit-mask-image: url\("\.\./\.\./images/social/' + $i + '\.svg"\); mask-image: url\("\.\./\.\./images/social/' + $i + '\.svg"\); \}')) { $f.Add('B25 icona ' + $i) } }
    return $f
}

function Get-IconFailures {
    $f = New-Object Collections.Generic.List[string]
    foreach ($k in 'chat', 'phone', 'email') {
        $path = Join-Path $root ('Public\assets\images\social\' + $k + '.svg')
        if (-not (Test-Path -LiteralPath $path)) { $f.Add('C1 icona mancante: ' + $k); continue }
        $svg = [IO.File]::ReadAllText($path)
        if ($svg -notmatch '^<svg role="img" viewBox="0 0 (24 24|1024 1024)" xmlns="http://www\.w3\.org/2000/svg"><title>') { $f.Add('C2 icona non SVG semplice: ' + $k) }
        if ($svg -match '(?i)<script|\son[a-z]+=|href=|xlink|<style|foreignObject|url\(') { $f.Add('C3 icona con contenuto attivo: ' + $k) }
    }
    return $f
}

$fails = New-Object Collections.Generic.List[string]
foreach ($x in (Get-BehaviourFailures $files.policy)) { $fails.Add($x) }
foreach ($x in (Get-SourceFailures $files)) { $fails.Add($x) }
foreach ($x in (Get-IconFailures)) { $fails.Add($x) }
if ($fails.Count -gt 0) { $fails | ForEach-Object { Write-Host ('  FAIL ' + $_) }; Write-Host 'CONTACT_WIDGET FAIL'; exit 1 }

# ---- (C) mutazioni ------------------------------------------------------------------------------------------------------------------------
$behaviourMutants = @(
    @{ Id = 'M1 spunta Pulsante ignorata'; Old = 'If widgetOn AndAlso row.ShowWidget = 1 Then items.Add(item)'; New = 'If widgetOn Then items.Add(item)' },
    @{ Id = 'M2 spunta Scheda ignorata'; Old = 'If product Is Nothing AndAlso row.ShowProduct = 1 AndAlso'; New = 'If product Is Nothing AndAlso' },
    @{ Id = 'M3 scheda legata alla regola'; Old = 'If product Is Nothing AndAlso row.ShowProduct = 1 AndAlso'; New = 'If widgetOn AndAlso product Is Nothing AndAlso row.ShowProduct = 1 AndAlso' },
    @{ Id = 'M4 canale fuori elenco'; Old = 'Return New String() {"whatsapp", "telegram", "facebook", "call", "email"}'; New = 'Return New String() {"whatsapp", "telegram", "facebook", "call", "email", "instagram"}' },
    @{ Id = 'M5 doppione ammesso'; Old = 'If counts(key) <> 1 Then Continue For'; New = '' },
    @{ Id = 'M6 un WhatsApp con orari = collegamento'; Old = ' AndAlso OpeningHours.Length = 0'; New = '' },
    @{ Id = 'M7 colore senza contrasto'; Old = 'If 1.05 / (luminance + 0.05) < 3.0 Then Return String.Empty'; New = '' },
    @{ Id = 'M8 telefono col validatore WhatsApp'; Old = 'Case "call" : Return KeepStoreContactLinks.BuildTelHref(value)'; New = 'Case "call" : Return KeepStoreShareLinks.NormalizeWhatsAppNumber(value)' },
    @{ Id = 'M9 testo non codificato'; Old = 'list.Append(HttpUtility.HtmlEncode(item.Label))'; New = 'list.Append(item.Label)' },
    @{ Id = 'M10 orari non codificati'; Old = '.Append(HttpUtility.HtmlEncode(model.OpeningHours))'; New = '.Append(model.OpeningHours)' },
    @{ Id = 'M11 nuova scheda anche per tel e mailto'; Old = 'If external Then list.Append('; New = 'list.Append(' },
    @{ Id = 'M12 regola spenta che mostra il pulsante'; Old = 'rules.Enabled = 1 AndAlso '; New = '' },
    @{ Id = 'M13 schema vecchio senza scheda'; Old = '        Return New KeepStoreContactModel(items, channel.CallToAction, "", channel.Position, "", "", True, True, item)'; New = '        Return New KeepStoreContactModel(items, channel.CallToAction, "", channel.Position, "", "", True, True, Nothing)' },
    @{ Id = 'M14 nessun ordinamento'; Old = '        ordered.Sort('; New = '        If False Then ordered.Sort(' }
)
$sourceMutants = @(
    @{ Id = 'S1 filtro azienda tolto'; File = 'loader'; Old = 'FROM social_buttons b WHERE b.company_id=@companyId AND b.enabled=1"'; New = 'FROM social_buttons b WHERE b.enabled=1"' },
    @{ Id = 'S2 righe spente lette'; File = 'loader'; Old = ' AND b.enabled=1"'; New = '"' },
    @{ Id = 'S3 database tolto dalla chiave'; File = 'loader'; Old = 'StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), companyId'; New = '"db", companyId' },
    @{ Id = 'S4 1054 = niente'; File = 'loader'; Old = 'If ex.Number = 1054 Then Return KeepStoreContactWidgetPolicy.FromLegacy(KeepStoreContactChannels.ReadChannel(connection, companyId))'; New = 'If ex.Number = 1054 Then Return KeepStoreContactModel.None' },
    @{ Id = 'S5 tinyint senza CAST'; File = 'loader'; Old = 'CAST(COALESCE(b.show_product,0) AS SIGNED)'; New = 'COALESCE(b.show_product,0)' },
    @{ Id = 'S6 pulsante nel checkout'; File = 'mvb'; Old = '            If IsCheckoutFlowPath(CurrentScriptPathLower()) Then Return
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
            If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return
            Dim model'; New = '            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
            If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return
            Dim model' },
    @{ Id = 'S7 widget di Google sempre a destra'; File = 'mvb'; Old = 'Dim whatsAppOnLeft As Boolean = _contactWidgetOnLeft'; New = 'Dim whatsAppOnLeft As Boolean = False' },
    @{ Id = 'S8 scheda dal pulsante'; File = 'pdp'; Old = 'KeepStoreContactWidget.ForCompany(tenant.CompanyId).ProductChannel'; New = 'If(KeepStoreContactWidget.ForCompany(tenant.CompanyId).WidgetItems.Count > 0, KeepStoreContactWidget.ForCompany(tenant.CompanyId).WidgetItems(0), Nothing)' },
    @{ Id = 'S9 pannello senza limite'; File = 'css'; Old = '  max-height: min(60vh, 360px);'; New = '' },
    @{ Id = 'S10 colore sul testo'; File = 'css'; Old = '  background: #fff;
  color: #1a1a1a;
  box-shadow'; New = '  background: var(--ks-contact-color);
  color: #fff;
  box-shadow' }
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
if ($bad -gt 0) { Write-Host 'CONTACT_WIDGET FAIL (mutanti)'; exit 1 }

# ---- (D) LAB: lettura reale su tabelle temporanee -----------------------------------------------------------------------------------------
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
        $work = Join-Path $env:TEMP ('ks-contactwidget-' + [Guid]::NewGuid().ToString('N'))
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
            $exe = Join-Path $work 'ContactWidgetLabHarness.exe'
            [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
            $ref = '/reference:' + (Join-Path $bin 'MySql.Data.dll')
            $sources = @('Tools\ContactWidgetLabHarness.vb', 'App_Code\KeepStoreContactWidget.vb', 'App_Code\KeepStoreContactWidgetPolicy.vb', 'App_Code\KeepStoreContactChannels.vb', 'App_Code\KeepStoreShareLinks.vb', 'App_Code\KeepStoreContactLinks.vb', 'App_Code\KeepStoreFooterSocialPolicy.vb') | ForEach-Object { Join-Path $root $_ }
            $build = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ /out:$exe $ref /reference:System.dll /reference:System.Data.dll /reference:System.Web.dll /reference:System.Configuration.dll /reference:System.Core.dll $sources 2>&1
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { $build | ForEach-Object { Write-Host ('  ' + $_) }; Write-Host 'CONTACT_WIDGET FAIL (harness LAB non compila)'; exit 1 }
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
            $summary = @($stdout -split "`r?`n" | Where-Object { $_ -match '^CONTACT_WIDGET_LAB ' }) | Select-Object -Last 1
            if ($proc.ExitCode -ne 0 -or $summary -notmatch 'FAIL=0$') {
                @($stdout -split "`r?`n" | Where-Object { $_ -match '^(FAIL|HARNESS_ERROR|CONTACT_WIDGET_LAB)' }) | ForEach-Object { Write-Host ('  ' + $_) }
                if ($stderr.Trim()) { Write-Host ('  stderr: ' + $stderr.Trim()) }
                Write-Host 'CONTACT_WIDGET FAIL (LAB)'; exit 1
            }
            $labNote = $summary
        } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
Write-Host ('CONTACT_WIDGET PASS (' + ($behaviourMutants.Count + $sourceMutants.Count) + ' mutanti; ' + $labNote + ')')
exit 0
