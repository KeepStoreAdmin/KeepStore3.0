[CmdletBinding()]
param([switch]$SkipMutants)

# HOME-VAT-NOTICE-POSITION-1A. La nota dei prezzi (Prezzi visualizzati IVA inclusa/esclusa) della HOME sta in fondo alla pagina:
# figlia diretta di section#ksHomePage, subito dopo la sezione delle marche e come ultimo contenuto della radice, con il pannello e il
# Literal ancora controlli server e senza classi o stili che la nascondano. Controlli sul markup di Default.aspx; mutanti sul testo in
# memoria (compresi i controesempi trovati dalla revisione ChatGPT). Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$markup = [IO.File]::ReadAllText((Join-Path $root 'Default.aspx'))

function Get-Attr([string]$Tag, [string]$Name) {
    $m = [regex]::Match($Tag, '(?i)\s' + $Name + '\s*=\s*(?:"([^"]*)"|''([^'']*)'')')
    if (-not $m.Success) { return $null }
    if ($m.Groups[1].Success) { return $m.Groups[1].Value }
    return $m.Groups[2].Value
}

# Fine (indice dopo il tag di chiusura) della section aperta in $Start, contando le section annidate.
function Get-SectionEnd([string]$Text, [int]$Start) {
    $depth = 0
    foreach ($m in [regex]::Matches($Text.Substring($Start), '(?i)<section\b|</section\s*>')) {
        if ($m.Value.StartsWith('</')) { $depth--; if ($depth -eq 0) { return $Start + $m.Index + $m.Length } } else { $depth++ }
    }
    return -1
}

function Find-SectionStart([string]$Text, [string]$Id) {
    foreach ($m in [regex]::Matches($Text, '(?i)<section\b[^>]*>')) { if ((Get-Attr $m.Value 'id') -ceq $Id) { return $m.Index } }
    return -1
}

function Find-Problems([string]$Text) {
    $p = New-Object 'System.Collections.Generic.List[string]'
    $panels = @([regex]::Matches($Text, '(?i)<asp:Panel\b[^>]*>') | Where-Object { (Get-Attr $_.Value 'ID') -ceq 'HomePriceDisplayNote' })
    if ($panels.Count -ne 1) { $p.Add('P1 pannello HomePriceDisplayNote presente ' + $panels.Count + ' volte'); return , $p }
    $tag = $panels[0].Value; $at = $panels[0].Index
    $close = $Text.IndexOf('</asp:Panel>', $at, [StringComparison]::OrdinalIgnoreCase)
    if ($close -lt 0) { $p.Add('P1 pannello non chiuso'); return , $p }
    $panelEnd = $close + '</asp:Panel>'.Length
    $inner = $Text.Substring($at + $tag.Length, $close - $at - $tag.Length)
    if ((Get-Attr $tag 'runat') -ine 'server') { $p.Add('P2 il pannello non e piu un controllo server') }
    if ((Get-Attr $tag 'Visible') -ine 'false') { $p.Add('P2 il pannello deve partire nascosto (Visible="false"): lo accende il codice') }
    $css = [string](Get-Attr $tag 'CssClass')
    if ($css -match '(?i)(^|\s)(d-none|invisible|visually-hidden|sr-only)(\s|$)' -or [string](Get-Attr $tag 'style') -match '(?i)display\s*:\s*none|visibility\s*:\s*hidden') { $p.Add('P2 il pannello e nascosto da classi o stili') }
    $lits = @([regex]::Matches($inner, '(?i)<asp:Literal\b[^>]*>') | Where-Object { (Get-Attr $_.Value 'ID') -ceq 'litHomePriceDisplayLabel' })
    if ($lits.Count -ne 1 -or (Get-Attr $lits[0].Value 'runat') -ine 'server') { $p.Add('P3 il pannello non contiene un solo litHomePriceDisplayLabel runat="server"') }
    $ksAt = Find-SectionStart $Text 'ksHomePage'
    $ksEnd = if ($ksAt -ge 0) { Get-SectionEnd $Text $ksAt } else { -1 }
    if ($ksEnd -lt 0) { $p.Add('P4 section#ksHomePage non trovata'); return , $p }
    if ($at -lt $ksAt -or $panelEnd -gt $ksEnd) { $p.Add('P4 la nota non e dentro section#ksHomePage'); return , $p }
    $brands = Find-SectionStart $Text 'HomeBrandsSection'
    $brandsEnd = if ($brands -ge 0) { Get-SectionEnd $Text $brands } else { -1 }
    if ($brandsEnd -lt 0) { $p.Add('P5 sezione HomeBrandsSection non trovata'); return , $p }
    if ($Text.Substring($brandsEnd, [Math]::Max(0, $at - $brandsEnd)).Trim() -ne '' -or $at -lt $brandsEnd) { $p.Add('P5 la nota non segue subito la sezione delle marche (stesso livello)') }
    $ksClose = $ksEnd - ([regex]::Match($Text.Substring(0, $ksEnd), '(?i)</section\s*>$').Length)
    if ($Text.Substring($panelEnd, [Math]::Max(0, $ksClose - $panelEnd)).Trim() -ne '') { $p.Add('P6 dopo la nota c''e altro contenuto della HOME') }
    # Figlia diretta: fra l'apertura della radice e la nota ogni section aperta e anche chiusa.
    $depth = 0
    foreach ($m in [regex]::Matches($Text.Substring($ksAt, $at - $ksAt), '(?i)<section\b|</section\s*>')) { if ($m.Value.StartsWith('</')) { $depth-- } else { $depth++ } }
    if ($depth -ne 1) { $p.Add('P7 la nota non e figlia diretta di section#ksHomePage') }
    $offers = Find-SectionStart $Text 'HomeOffersSection'
    if ($offers -ge 0 -and $at -lt $offers) { $p.Add('P8 la nota sta ancora prima di Occasione Imperdibile') }
    return , $p
}

# Con prezzi IVA esclusa le offerte lo dicono nel sottotitolo: Literal server codificato dentro HomeOffersSection, impostato solo con IsVatExcluded.
function Find-OffersVatProblems([string]$Aspx, [string]$Vb) {
    $p = New-Object 'System.Collections.Generic.List[string]'
    $offers = Find-SectionStart $Aspx 'HomeOffersSection'
    $offersEnd = if ($offers -ge 0) { Get-SectionEnd $Aspx $offers } else { -1 }
    if ($offersEnd -lt 0) { $p.Add('V1 sezione HomeOffersSection non trovata'); return , $p }
    $all = @([regex]::Matches($Aspx, '(?i)<asp:Literal\b[^>]*>') | Where-Object { (Get-Attr $_.Value 'ID') -ceq 'litHomeOffersVatNote' })
    $inside = @($all | Where-Object { $_.Index -gt $offers -and $_.Index -lt $offersEnd })
    if ($all.Count -ne 1 -or $inside.Count -ne 1) { $p.Add('V1 litHomeOffersVatNote deve esserci una volta, dentro le offerte') }
    elseif ((Get-Attr $inside[0].Value 'runat') -ine 'server' -or (Get-Attr $inside[0].Value 'Mode') -cne 'Encode') { $p.Add('V2 litHomeOffersVatNote deve essere runat="server" Mode="Encode"') }
    $sets = [regex]::Matches($Vb, 'litHomeOffersVatNote\.Text\s*=')
    $good = [regex]::Matches($Vb, 'litHomeOffersVatNote\.Text\s*=\s*If\(_priceDisplayContext\.IsVatExcluded,\s*" Prezzi IVA esclusa\.",\s*String\.Empty\)')
    if ($sets.Count -ne 1 -or $good.Count -ne 1) { $p.Add('V3 la riga delle offerte non e impostata una sola volta e solo con IsVatExcluded') }
    return , $p
}

$code = [IO.File]::ReadAllText((Join-Path $root 'Default.aspx.vb'))
$fails = New-Object 'System.Collections.Generic.List[string]'
foreach ($x in (Find-Problems $markup)) { $fails.Add($x) }
foreach ($x in (Find-OffersVatProblems $markup $code)) { $fails.Add($x) }
foreach ($f in $fails) { Write-Host ('  FAIL ' + $f) }
if ($fails.Count -eq 0) { Write-Host '  ok   nota dei prezzi in fondo alla HOME: figlia diretta di section#ksHomePage, dopo le marche, ultima, controlli server intatti' }

if (-not $SkipMutants -and $fails.Count -eq 0) {
    $pm = [regex]::Match($markup, '(?s)\r?\n[ \t]*<asp:Panel\s+ID="HomePriceDisplayNote".*?</asp:Panel>')
    $panelText = $pm.Value.TrimStart()
    $without = $markup.Remove($pm.Index, $pm.Length)
    $offersAt = $without.IndexOf('<section id="HomeOffersSection"')
    $mutants = @(
        @{ Id = 'MT1_POSIZIONE_VECCHIA'; Text = $without.Insert($offersAt, $panelText + "`r`n`r`n    ") },
        @{ Id = 'MT2_DUPLICATO'; Text = $markup.Insert($markup.IndexOf('<section id="HomeOffersSection"'), $panelText + "`r`n`r`n    ") },
        @{ Id = 'MT3_LITERAL_NON_SERVER'; Text = $markup.Replace('<asp:Literal ID="litHomePriceDisplayLabel" runat="server"', '<asp:Literal ID="litHomePriceDisplayLabel"') },
        @{ Id = 'MT4_DENTRO_ALTRA_SECTION'; Text = $markup.Remove($pm.Index, $pm.Length).Insert($pm.Index, "`r`n    <section id=""Other"">" + $panelText + '</section>') },
        @{ Id = 'MT5_NASCOSTA_D_NONE'; Text = [regex]::Replace($markup, '(<asp:Panel\s+ID="HomePriceDisplayNote"[^>]*CssClass=")', '$1d-none ') },
        @{ Id = 'MT6_PARAGRAFO_DOPO'; Text = $markup.Insert($pm.Index + $pm.Length, "`r`n    <p>altro</p>") },
        @{ Id = 'MT7_FUORI_DA_KSHOMEPAGE'; Text = $without.Insert($without.IndexOf('</asp:Content>', $without.IndexOf('<asp:Content ID="cntMain"')), $panelText + "`r`n") }
    )
    foreach ($m in $mutants) {
        if ((Find-Problems $m.Text).Count -gt 0) { Write-Host ('  ok   ' + $m.Id + ' scoperta') } else { Write-Host ('  FAIL ' + $m.Id + ' non scoperta'); $fails.Add($m.Id) }
    }
    $codeMutants = @(
        @{ Id = 'MT8_RIGA_OFFERTE_SEMPRE'; Aspx = $markup; Vb = $code.Replace('If(_priceDisplayContext.IsVatExcluded, " Prezzi IVA esclusa."', 'If(True, " Prezzi IVA esclusa."') },
        @{ Id = 'MT9_RIGA_OFFERTE_INVERTITA'; Aspx = $markup; Vb = $code.Replace('If(_priceDisplayContext.IsVatExcluded,', 'If(_priceDisplayContext.IsVatIncluded,') },
        @{ Id = 'MT10_LITERAL_OFFERTE_TOLTO'; Aspx = [regex]::Replace($markup, '<asp:Literal ID="litHomeOffersVatNote"[^>]*/>', ''); Vb = $code },
        @{ Id = 'MT11_LITERAL_OFFERTE_NON_CODIFICATO'; Aspx = $markup.Replace('ID="litHomeOffersVatNote" runat="server" Mode="Encode"', 'ID="litHomeOffersVatNote" runat="server"'); Vb = $code }
    )
    foreach ($m in $codeMutants) {
        if ((Find-OffersVatProblems $m.Aspx $m.Vb).Count -gt 0) { Write-Host ('  ok   ' + $m.Id + ' scoperta') } else { Write-Host ('  FAIL ' + $m.Id + ' non scoperta'); $fails.Add($m.Id) }
    }
}
if ($fails.Count -gt 0) { Write-Host ('HOME_PRICE_NOTE FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'HOME_PRICE_NOTE PASS'
