[CmdletBinding()]
param([switch]$SkipMutations, [string]$ScreenshotDir = '')

# DOCUMENT-DETAIL-MOBILE-1A e 1B - righe del documento (documentidettaglio.aspx) su telefono e tablet in verticale, misurate in Edge headless.
# Il VERO markup delle due griglie (spedizione gratis e righe standard) e reso come lo scrive GridView, con i VERI fogli di Page.master
# nel loro ordine e order-ui.css. Righe di prova: con variante, senza variante, testi e importi estremi.
# Sotto 992 px: nessuno scorrimento orizzontale, ogni testo dentro la sua cella, nessun testo sopra quello di un'altra cella, etichette
# visibili, taglia e colore visibili solo dove ci sono. Da 992 px in su e in stampa: geometria e stile identici a prima, cioe alla stessa
# pagina senza il blocco CSS, la classe e le etichette del task. Mutazioni su copie in memoria. NON prova login e ciclo WebForms.
# Solo ASCII: Windows PowerShell 5.1.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $repoRoot $rel), [Text.Encoding]::UTF8).Replace("`r`n", "`n") }

$aspx = Read-Repo 'documentidettaglio.aspx'
$css = Read-Repo 'Public/assets/keepstore/css/order-ui.css'
$master = Read-Repo 'Page.master'
$cssRoot = 'file:///' + ((Join-Path $repoRoot 'Public/assets/keepstore/') -replace '\\', '/')
$euro = ' ' + [char]0x20AC
$blockRx = '(?s)/\* DOCUMENT-DETAIL-MOBILE-1A.*?/\* fine DOCUMENT-DETAIL-MOBILE-1A \*/\n?'
$labelRx = '<span class="ks-order-lines__label">[^<]*</span>'

$rows = @{
    GridView2 = @(@{ Name = 'Maglia in omaggio con spedizione gratis'; Ean = ''; Code = 'KSTC-G'; Brand = ''; Variant = 'Taglia M, colore Blu'; Price = '19,90'; Qty = '1'; Total = '19,90' })
    GridView1 = @(
        @{ Name = 'Notebook 15,6 pollici con processore a otto core, 16 GB di memoria e disco da 512 GB, tastiera italiana'; Ean = '8059876543210'; Code = 'NB156-16-512'; Brand = 'Marca di prova'; Variant = 'Taglia L, colore Rosso'; Price = '1.234,56'; Qty = '2'; Total = '2.469,12' },
        @{ Name = 'Cavo HDMI'; Ean = ''; Code = 'HDMI2'; Brand = ''; Variant = ''; Price = '7,90'; Qty = '1'; Total = '7,90' },
        @{ Name = 'Tappeto'; Ean = '8059876543241'; Code = 'TAP'; Brand = 'Marca'; Variant = 'Colore Blu'; Price = '19,90'; Qty = '3'; Total = '59,70' },
        @{ Name = ('X' * 60); Ean = '8059876543234'; Code = ('C' * 45); Brand = ('M' * 40); Variant = 'Taglia 44/46 extra lunga, colore Verde petrolio melange'; Price = '123.456,78'; Qty = '1000'; Total = '999.999,99' }
    )
}

$expected = @{}
foreach ($k in $rows.Keys) { $expected[$k] = @(foreach ($q in $rows[$k]) { , @(@($q.Name, $q.Ean, $q.Code, $q.Brand, $q.Variant), @($q.Price + $euro), @($q.Qty), @($q.Total + $euro)) }) }
$expectedJson = ConvertTo-Json $expected -Depth 6 -Compress

function Render-Grid([string]$source, [string]$id) {
    $g = [regex]::Match($source, '(?s)<asp:GridView ID="' + $id + '"([^>]*)>(.*?)</asp:GridView>')
    if (-not $g.Success) { throw ('GRID_NOT_FOUND ' + $id) }
    $cls = [regex]::Match($g.Groups[1].Value, 'CssClass="([^"]*)"').Groups[1].Value
    $rowCls = [regex]::Match($g.Groups[1].Value, 'RowStyle-CssClass="([^"]*)"').Groups[1].Value
    $fields = @([regex]::Matches($g.Groups[2].Value, '(?s)<asp:TemplateField HeaderText="([^"]*)"[^>]*>(.*?)</asp:TemplateField>'))
    if ($fields.Count -ne 4) { throw ('FOUR_COLUMNS_EXPECTED ' + $fields.Count) }
    $h = '<div><table class="' + $cls + '" cellspacing="0" cellpadding="0" border="0" id="' + $id + '" style="width:100%;border-collapse:collapse;"><tr style="font-weight:bold;">'
    foreach ($f in $fields) { $h += '<th scope="col">' + $f.Groups[1].Value + '</th>' }
    $h += '</tr>'
    $n = 0
    foreach ($r in $rows[$id]) {
        $h += '<tr class="' + $rowCls + '"' + $(if ($n % 2) { ' style="background-color:WhiteSmoke;"' } else { '' }) + '>'
        foreach ($f in $fields) {
            $body = $f.Groups[2].Value
            $style = [regex]::Match($body, '<ItemStyle ([^>]*)/>').Groups[1].Value
            $attr = ''
            $al = [regex]::Match($style, 'HorizontalAlign="(\w+)"'); if ($al.Success) { $attr += ' align="' + $al.Groups[1].Value.ToLowerInvariant() + '"' }
            if ($style.Contains('Wrap="False"')) { $attr += ' style="white-space:nowrap;"' }
            $t = [regex]::Match($body, '(?s)<ItemTemplate>(.*?)</ItemTemplate>').Groups[1].Value
            $t = [regex]::Replace($t, '(?s)<asp:HyperLink [^>]*?CssClass="([^"]*)".*?/>', { param($m) '<a class="' + $m.Groups[1].Value + '" href="#">' + $r.Name + '</a>' })
            $t = $t.Replace('<%# SafeImg(Eval("Img1")) %>', 'data:image/gif;base64,R0lGODlhAQABAAAAACwAAAAAAQABAAA=')
            $t = $t.Replace('<%# Eval("Ean") %>', $r.Ean).Replace('<%# Eval("Codice") %>', $r.Code).Replace('<%# Eval("MarcheDescrizione") %>', $r.Brand)
            $t = $t.Replace('<%# Server.HtmlEncode(KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore"))) %>', $r.Variant)
            $t = $t.Replace('<%# Eval("PrezzoIvato", "{0:C}") %>', $r.Price + $euro).Replace('<%# Eval("ImportoIvato", "{0:C}") %>', $r.Total + $euro).Replace('<%# Eval("Qnt") %>', $r.Qty)
            if ($t -match '<%|<asp:') { throw ('EXPRESSION_LEFT ' + $id) }
            $h += '<td' + $attr + '>' + $t + '</td>'
        }
        $h += '</tr>'; $n++
    }
    return ($h + '</table></div>')
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-docmobile-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $work | Out-Null
function New-Page([string]$name, [string]$pageAspx, [string]$pageCss) {
    $sheet = Join-Path $work ($name + '.css'); [IO.File]::WriteAllText($sheet, $pageCss, $utf8)
    $links = ''
    foreach ($m in [regex]::Matches($master, 'ThemeManager\.Asset\("([^"]+\.css)"\)|ContentPlaceHolder ID="HeadContent"')) {
        if ($m.Groups[1].Success) { $links += '<link rel="stylesheet" href="' + $cssRoot + $m.Groups[1].Value + '">' } else { $links += '<link rel="stylesheet" href="' + $name + '.css">' }
    }
    $html = '<!doctype html><html lang="it"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">' + $links + '</head><body><div id="wrapper"><section class="tf-sp-2 ks-order-detail"><div class="container"><div class="tf-order-detail"><div class="order-detail-wrap ks-confirm-card ks-confirm-card--wide"><h5 class="fw-bold">Riepilogo ordine</h5>' + (Render-Grid $pageAspx 'GridView2') + (Render-Grid $pageAspx 'GridView1') + '</div></div></div></section></div></body></html>'
    $path = Join-Path $work ($name + '.html'); [IO.File]::WriteAllText($path, $html, $utf8)
    return ('file:///' + ($path -replace '\\', '/'))
}

$measureJs = @'
(function(){
  var want=__WANT__;
  var out={fails:[],sig:[]}, phone=window.matchMedia('screen and (max-width: 991.98px)').matches;
  function add(s){ if(out.fails.indexOf(s)<0) out.fails.push(s); }
  if(document.documentElement.scrollWidth>document.documentElement.clientWidth) add('SCROLL');
  function boxes(td){ var r=[], w=document.createTreeWalker(td,NodeFilter.SHOW_TEXT), n; while(n=w.nextNode()){ if(!n.textContent.trim()) continue; var g=document.createRange(); g.selectNodeContents(n); [].forEach.call(g.getClientRects(),function(q){ if(q.width>0&&q.height>0) r.push(q); }); } [].forEach.call(td.querySelectorAll('img'),function(i){ r.push(i.getBoundingClientRect()); }); return r; }
  function flat(t){ return t.replace(/\s+/g,' '); }
  if(phone && [].some.call(document.querySelectorAll('.ks-order-lines th'),function(h){ return h.getBoundingClientRect().height>0; })) add('HEAD_SHOWN');
  Object.keys(want).forEach(function(id){ var trs=document.querySelectorAll('#'+id+' tr.tf-order-item'); if(trs.length!==want[id].length) add('ROWS '+id+' '+trs.length);
    [].forEach.call(trs,function(tr,n){ if(tr.cells.length!==4) add('CELLS '+id);
      [].forEach.call(tr.cells,function(td,i){ var t=flat(td.innerText); if(want[id][n]) want[id][n][i].forEach(function(x){ if(t.indexOf(flat(x))<0) add('TEXT_MISSING '+id+' '+i); });
        if(phone&&i>0){ var l=td.querySelector('.ks-order-lines__label'); if(!l||l.getBoundingClientRect().height<1||flat(l.innerText).trim()!==['','Prezzo','Q.t\u00e0','Totale'][i]) add('LABEL '+id); if(td.getBoundingClientRect().top<tr.cells[0].getBoundingClientRect().bottom-1) add('NOT_BELOW '+id); } }); }); });
  document.querySelectorAll('tr.tf-order-item').forEach(function(tr){
    var id=tr.closest('table').id, tds=[].slice.call(tr.cells), all=tds.map(boxes), row=tr.getBoundingClientRect();
    tds.forEach(function(td,i){ var c=td.getBoundingClientRect(); if(!all[i].length) add('EMPTY_CELL '+id);
      all[i].forEach(function(q){ if(q.left<c.left-1||q.right>c.right+1||q.right>row.right+1||q.top<c.top-1||q.bottom>c.bottom+1) add('TEXT_OUT '+id);
        for(var k=i+1;k<all.length;k++) all[k].forEach(function(p){ if(q.left<p.right-1&&p.left<q.right-1&&q.top<p.bottom-1&&p.top<q.bottom-1) add('OVERLAP '+id); }); }); });
    if(phone){
      if(tds[0].getBoundingClientRect().width<row.width*0.9) add('PRODUCT_NOT_FULL '+id);
          }
  });
  document.querySelectorAll('table, table *').forEach(function(e){ if(e.classList.contains('ks-order-lines__label')){ if(!phone && getComputedStyle(e).display!=='none') add('LABEL_SHOWN'); return; }
    var r=e.getBoundingClientRect(), s=getComputedStyle(e); out.sig.push([e.tagName,r.left,r.top,r.width,r.height,s.display,s.padding,s.margin,s.border,s.fontSize,s.fontWeight,s.color,s.textAlign,s.backgroundColor].join('|')); });
  out.sig=out.sig.join('\n');
  return JSON.stringify(out);
})()
'@

$phones = @(320, 360, 390, 430, 576, 768, 820, 834, 991); $wides = @(992, 1024, 1280)
$script:browser = $null
function Set-Width([int]$w, [string]$media = '') {
    $null = Invoke-KsCdp $script:browser 'Emulation.setEmulatedMedia' @{ media = $media }
    $null = Invoke-KsCdp $script:browser 'Emulation.setDeviceMetricsOverride' @{ width = $w; height = 900; deviceScaleFactor = 1; mobile = ($w -lt 992) }
}
function Measure-Page { return (Invoke-KsJs $script:browser $measureJs.Replace('__WANT__', $expectedJson) | ConvertFrom-Json) }
function Get-Reference([string]$url) {
    Open-KsUrl $script:browser $url
    $ref = @{}
    foreach ($w in $wides) { Set-Width $w; $ref['' + $w] = (Measure-Page).sig }
    Set-Width 700 'print'; $ref['print'] = (Measure-Page).sig
    return $ref
}
function Test-Page([string]$url, $ref, [string]$shots = '') {
    $f = New-Object Collections.Generic.List[string]
    Open-KsUrl $script:browser $url
    foreach ($w in $phones) {
        Set-Width $w; $m = Measure-Page
        foreach ($x in $m.fails) { $f.Add('' + $w + ' ' + $x) }
        if ($shots) { Save-KsScreenshot $script:browser (Join-Path $shots ('righe-' + $w + '.png')) -FullPage }
    }
    foreach ($w in $wides) { Set-Width $w; $m = Measure-Page; if ($m.sig -cne $ref['' + $w]) { $f.Add('' + $w + ' WIDE_CHANGED') }; foreach ($x in @($m.fails | Where-Object { $_ -match 'LABEL_SHOWN|ROWS|CELLS|TEXT_MISSING' })) { $f.Add('' + $w + ' ' + $x) } }
    Set-Width 700 'print'; $m = Measure-Page; if ($m.sig -cne $ref['print']) { $f.Add('PRINT_CHANGED') }; if (@($m.fails) -contains 'LABEL_SHOWN') { $f.Add('PRINT_LABEL_SHOWN') }
    return , $f
}

$failures = 0
try {
    $script:browser = Start-KsBrowser -LoopbackHosts @('localhost') -Width 390 -Height 900
    if ($ScreenshotDir) { New-Item -ItemType Directory -Force -Path $ScreenshotDir | Out-Null }
    $oldAspx = [regex]::Replace($aspx, $labelRx, '').Replace(' ks-order-lines"', '"'); $oldCss = [regex]::Replace($css, $blockRx, '')
    $ref = Get-Reference (New-Page 'prima' $oldAspx $oldCss)
    $r = Test-Page (New-Page 'ora' $aspx $css) $ref $ScreenshotDir
    if ($r.Count) { $failures++; Write-Output ('FAIL righe del documento: ' + ($r -join '; ')) } else { Write-Output 'OK   righe del documento: 320-991 leggibili, da 992 in su e in stampa identiche a prima' }
    if (-not $SkipMutations) {
        $muts = @(
            @{ Id = 'M1_senza_blocco'; T = 'css'; Rx = $blockRx; New = ''; Red = 'OVERLAP GridView1' },
            @{ Id = 'M2_prodotto_non_a_tutta_larghezza'; T = 'css'; Rx = 'flex: 0 0 100%;'; New = 'flex: 1 1 0;'; Red = 'PRODUCT_NOT_FULL' },
            @{ Id = 'M3_soglia_troppo_larga'; T = 'css'; Rx = 'screen and \(max-width: 991\.98px\)'; New = 'screen and (max-width: 1199px)'; Red = '992 WIDE_CHANGED' },
            @{ Id = 'M4_anche_in_stampa'; T = 'css'; Rx = 'screen and \(max-width: 991\.98px\)'; New = '(max-width: 991.98px)'; Red = 'PRINT_CHANGED' },
            @{ Id = 'M5_testi_lunghi_senza_a_capo'; T = 'css'; Rx = 'overflow-wrap: anywhere;'; New = ''; Red = '390 SCROLL' },
            @{ Id = 'M6_griglia_spedizione_gratis_esclusa'; T = 'aspx'; Rx = '(?<=ID="GridView2"[^>]*CssClass="[^"]*) ks-order-lines'; New = ''; Red = 'OVERLAP GridView2' },
            @{ Id = 'M7_importo_nascosto'; T = 'css'; Rx = '(?=/\* fine )'; New = '.ks-order-lines td:nth-child(2) .fw-medium { display: none; } '; Red = 'TEXT_MISSING GridView1 1' },
            @{ Id = 'M8_importi_lunghi_senza_a_capo'; T = 'css'; Rx = 'flex-wrap: wrap;'; New = ''; Red = '320 ' },
            @{ Id = 'M9_testata_visibile'; T = 'css'; Rx = 'tr:not\(\.tf-order-item\)'; New = 'thead'; Red = 'HEAD_SHOWN' },
            @{ Id = 'M10_solo_telefono'; T = 'css'; Rx = 'max-width: 991\.98px'; New = 'max-width: 767.98px'; Red = '820 TEXT_OUT GridView2' },
            @{ Id = 'M11_etichette_nascoste_sul_tablet'; T = 'css'; Rx = '(?=/\* fine )'; New = '@media (min-width: 768px) { .ks-order-detail .ks-order-lines .ks-order-lines__label { display: none; } } '; Red = '820 LABEL GridView1' }
        )
        foreach ($mu in $muts) {
            $a = $aspx; $c = $css
            if ($mu.T -eq 'css') { $c = [regex]::Replace($css, $blockRx, { param($m) [regex]::Replace($m.Value, $mu.Rx, $mu.New) }) } else { $a = [regex]::Replace($aspx, $mu.Rx, $mu.New) }
            if ($a -ceq $aspx -and $c -ceq $css) { $failures++; Write-Output ('FAIL ' + $mu.Id + ' non applicabile'); continue }
            $r = Test-Page (New-Page $mu.Id $a $c) $ref
            if (@($r | Where-Object { $_.Contains($mu.Red) }).Count) { Write-Output ('OK   ' + $mu.Id + ' vista (' + $mu.Red + ')') } else { $failures++; Write-Output ('FAIL ' + $mu.Id + ' non vista: ' + ($r -join '; ')) }
        }
    }
} finally {
    if ($script:browser) { Stop-KsBrowser $script:browser }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failures) { Write-Output 'DOCUMENT_DETAIL_MOBILE_FAIL'; exit 1 }
Write-Output 'DOCUMENT_DETAIL_MOBILE_PASS'
