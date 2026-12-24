[CmdletBinding()]
param([switch]$Mutants, [string]$MutantFilter = '', [switch]$SourceOnly, [switch]$Inject, [string]$Group = '', [string]$Mutant = '',
    [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CATALOG-FILTERS-PANEL-COUNTS-1A - telefono: i numeri accanto ai valori dei filtri seguono le scelte gia fatte nel pannello, prima di
# "Mostra N risultati". Oracolo: voci, ordine e numeri del pannello sono quelli della pagina aperta direttamente con lo stesso
# indirizzo (una scelta rimasta senza articoli resta con 0, per poterla togliere); nessuna richiesta in piu; il valore toccato non si
# sposta; Annulla, ripensamento e schermo largo riportano il pannello com'era; un filtro tolto fa comparire i valori che mancavano;
# vince l'ultima scelta; rete che non risponde o nessun risultato: mai numeri falsi. Browser vero a 390 px sul sito LAB, cinque gruppi indipendenti in parallelo.
# -Inject: script e stile di questa copia messi nel browser al posto di quelli del sito, che non si tocca (usato anche dalle
# mutazioni, -Mutants). Senza -Inject i file del sito si allineano a questa copia e poi si rimettono. Solo ASCII.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$ui = 'Public\assets\keepstore\js\catalog-ui.js'
$uiCss = 'Public\assets\keepstore\css\catalog-filters-ui.css'
$files = @($ui, $uiCss, 'articoli.aspx')
$fail = 0; $checks = 0
$mutantList = @(
    @{ id = 'MU1'; from = 'multi.forEach(function (key) { paintSection(key, facetSection(from, key)); });'; to = ''; group = 'A'; expect = 'P01' },
    @{ id = 'MU2'; from = 'preview.gen++; preview.pending = false;'; to = 'preview.pending = false;'; group = 'B'; expect = 'P12' },
    @{ id = 'MU3'; from = "      restoreSections();`r`n      batch.nodes.forEach("; to = "      batch.nodes.forEach("; group = 'A'; expect = 'P06' },
    @{ id = 'MU4'; from = 'batchNodes().some('; to = 'batch.nodes.some('; group = 'D'; expect = 'P08' },
    @{ id = 'MU5'; from = '!facetOption(next, value) && facetOption(mine, value)'; to = 'false'; group = 'C'; expect = 'P14' },
    @{ id = 'MU6'; from = 'String(label.textContent'; to = 'String(item.textContent'; group = 'D'; expect = 'P16' },
    @{ id = 'MU7'; from = "applyLabel(null); setCounts('off'); }"; to = "applyLabel(null); }"; group = 'B'; expect = 'P10' },
    @{ id = 'MU8'; from = 'body.scrollTop += delta;'; to = ''; group = 'E'; expect = 'P18' }
)
function Assert-Step([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }

$uiText = [IO.File]::ReadAllText((Join-Path $root $ui))
Assert-Step 'S01' ($uiText.Contains('CATALOG-FILTERS-PANEL-COUNTS-1A')) 'i numeri del pannello si aggiornano dalla risposta gia ricevuta'
if ($SourceOnly) { Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail); if ($fail) { exit 1 }; Write-Host 'CATALOG_FILTERS_PANEL_COUNTS_PASS (senza LAB)'; exit 0 }

. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$helpers = @'
// Aiuti della prova: numeri del pannello confrontati con quelli della pagina aperta direttamente con lo stesso indirizzo.
(function(){
 function sel(){return '#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key][data-ks-batch-value]';}
 function num(a){var s=a.querySelector('small');return s?String(s.textContent||'').replace(/\s+/g,''):'';}
 function read(root){var o={};[].forEach.call(root.querySelectorAll(sel()),function(a){var k=a.getAttribute('data-ks-batch-key');if(['mr','tp','gr','sg'].indexOf(k)<0)return;o[k+':'+a.getAttribute('data-ks-batch-value')]={n:num(a),off:a.getAttribute('aria-disabled')==='true',on:a.classList.contains('active'),hid:!!a.closest('[hidden]')};});return o;}
 var T=window.__pc={};
 T.read=function(){return read(document);};
 T.snap=function(){return JSON.stringify([].map.call(document.querySelectorAll('#ksCatalogFiltersPanel .ks-filter-list'),function(l){return l.innerHTML.replace(/\s+/g,' ');}));};
 T.pick=function(k,i){var a=[].filter.call(document.querySelectorAll('#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key='+k+']'),function(x){return !x.classList.contains('active')&&x.getAttribute('aria-disabled')!=='true';})[i||0];return a?a.getAttribute('data-ks-batch-value'):'';};
 T.click=function(k,v){var a=document.querySelector('#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key='+k+'][data-ks-batch-value="'+v+'"]');if(!a)return 'no';var y=a.getBoundingClientRect().top;a.click();T.y=y;T.a=a;return 'ok';};
 T.direct=function(u){T.d=null;fetch(u,{credentials:'same-origin'}).then(function(r){return r.text();}).then(function(t){var d=new DOMParser().parseFromString(t,'text/html');T.d=read(d);});return 1;};
 // Differenze con la pagina: numero o voce diversa, voce che manca, voce in piu (ammessa solo se scelta, con 0), ordine delle voci.
 T.diff=function(){var p=T.read(),d=T.d,o=[],k,off=!!document.querySelector('#ksCatalogFiltersPanel.ks-counts-off');for(k in d){if(!p[k])o.push(k+' manca');else if(p[k].n!==d[k].n||off)o.push(k+' '+p[k].n+'/'+d[k].n);}for(k in p){if(!d[k]&&!(p[k].on&&p[k].n==='0'))o.push(k+' '+p[k].n+' in piu');}
  var ps=Object.keys(p).filter(function(x){return d[x];}).join(),ds=Object.keys(d).filter(function(x){return p[x];}).join();if(ps!==ds)o.push('ordine');return JSON.stringify({n:o.length,first:o.slice(0,5),server:Object.keys(d).length,panel:Object.keys(p).length});};
 T.plain=function(){return JSON.stringify([].map.call(document.querySelectorAll('#ksCatalogFiltersPanel .ks-facet-list a.ks-filter-option'),function(a){return a.getAttribute('data-ks-batch-value')+a.querySelector('small').textContent+(a.classList.contains('active')?'*':'');}));};
 T.lists=function(){return JSON.stringify(Object.keys(T.read()));};
 T.numbersHidden=function(){return [].every.call(document.querySelectorAll('#ksCatalogFiltersPanel .ks-facet-list .ks-filter-option small'),function(s){return getComputedStyle(s).visibility==='hidden';});};
 // Richieste della pagina del catalogo, contate senza cambiarle.
 var f=window.fetch;T.calls=0;T.fail=0;T.delay=0;
 window.fetch=function(u){var s=String((u&&u.url)||u);if(/articoli\.aspx/i.test(s)&&!T.mine){T.calls++;if(T.fail>0){T.fail--;return Promise.reject(new TypeError('prova'));}if(T.gate){T.gate=0;return f.apply(this,arguments).then(function(r){return r.text();}).then(function(x){T.arrived=1;return new Promise(function(ok){T.open=function(){ok({status:200,url:new URL(s,location.href).href,text:function(){return Promise.resolve(x);}});};});});}var w=T.delay;T.delay=0;if(w){var a=arguments;return new Promise(function(r){setTimeout(r,w);}).then(function(){return f.apply(window,a);});}}return f.apply(this,arguments);};
 var dir=T.direct;T.direct=function(u){T.mine=true;try{return dir(u);}finally{T.mine=false;}};
 return 1;
})()
'@
$base = 'https://www.taikun.it:18843'
$label = "document.querySelector('#ksCatalogFiltersPanel [data-ks-batch-apply]').textContent.trim()"
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
function Wait-Js($b, [string]$expr, [int]$seconds = 30) {
    for ($i = 0; $i -lt $seconds * 5; $i++) { try { if ((Js $b $expr) -eq 'true') { return $true } } catch { }; Start-Sleep -Milliseconds 200 }
    return $false
}
function Open-Panel($b, [string]$path) {
    Open-KsUrl $b ($base + $path) 300 | Out-Null
    $null = Wait-Js $b "document.readyState==='complete'&&!!window.KeepStoreCatalogLive" 60
    $null = Js $b $helpers
    $null = Js $b "document.getElementById('filterShop').click();1"
    $null = Wait-Js $b "document.body.classList.contains('ks-catalog-filters-open')" 10
}
# Il pulsante con il totale dice che l'ultima risposta e arrivata e dipinta.
function Wait-Total($b) { Start-Sleep -Milliseconds 500; return (Wait-Js $b ("/^(Mostra [0-9.]+ risultat|Nessun risultato)/.test(" + $label + ")") 40) }
function Read-Diff($b, [string]$path) {
    $null = Js $b ("__pc.direct('" + $path + "')"); $null = Wait-Js $b '!!__pc.d' 40
    return (ConvertFrom-Json (Js $b '__pc.diff()'))
}
function Say($d) { return ('differenze ' + $d.n + ' (' + (@($d.first) -join '; ') + '), valori del server ' + $d.server) }

function Invoke-Scenario([string]$Name) {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        if ($Inject) {
            $source = $uiText
            $mu = $mutantList | Where-Object { $_.id -eq $Mutant }
            if ($mu) { if (-not $source.Contains($mu.from)) { throw ('mutazione non applicabile ' + $Mutant) }; $source = $source.Replace($mu.from, $mu.to) }
            $sheet = ConvertTo-Json ([IO.File]::ReadAllText((Join-Path $root $uiCss)))
            $null = Invoke-KsCdp $b 'Network.enable' @{}
            $null = Invoke-KsCdp $b 'Network.setBlockedURLs' @{ urls = @('*catalog-ui.js*') }
            $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = ("if(/articoli/.test(location.pathname)){document.addEventListener('DOMContentLoaded',function(){var s=document.createElement('style');s.textContent=" + $sheet + ";document.head.appendChild(s);});" + $source + '}') }
        }
        $q = '/articoli.aspx?q=cuffie'
        Open-Panel $b $q
        $mr = Js $b "__pc.pick('mr',0)"
        switch ($Name) {
        'A' {
        Open-Panel $b $q
        $snap0 = Js $b '__pc.snap()'
        $null = Js $b "__pc.click('mr','$mr')"
        $ok = Wait-Total $b
        $dy = [double](Js $b 'Math.abs(__pc.a.getBoundingClientRect().top-__pc.y)')
        $d = Read-Diff $b ($q + '&mr=' + $mr)
        Assert-Step 'P01' ($ok -and $d.n -eq 0 -and $d.server -gt 0) ('dopo una marca i numeri sono quelli del server: ' + (Say $d))
        $calls = [int](Js $b '__pc.calls')
        Assert-Step 'P02' ($calls -eq 1) ('una sola richiesta per una scelta, come prima: ' + $calls)
        Assert-Step 'P03' ($dy -le 1) ('il valore toccato resta sotto il dito: spostamento ' + [Math]::Round($dy, 1) + ' px')
        $tp = Js $b "__pc.pick('tp',0)"
        $null = Js $b "__pc.click('tp','$tp')"
        $ok = Wait-Total $b
        $d = Read-Diff $b ($q + '&mr=' + $mr + '&tp=' + $tp)
        Assert-Step 'P04' ($ok -and $tp -ne '' -and $d.n -eq 0) ('dopo la seconda scelta: ' + (Say $d))
        $null = Js $b "__pc.click('tp','$tp')"; $null = Js $b "__pc.click('mr','$mr')"; Start-Sleep -Milliseconds 900
        Assert-Step 'P05' ((Js $b '__pc.snap()') -eq $snap0) 'tolte le scelte il pannello e identico all apertura'
        $null = Js $b "__pc.click('mr','$mr')"; $null = Wait-Total $b
        $null = Js $b "document.querySelector('#ksCatalogFiltersPanel [data-ks-batch-cancel]').click();1"; Start-Sleep -Milliseconds 400
        $null = Js $b "document.getElementById('filterShop').click();1"; Start-Sleep -Milliseconds 500
        Assert-Step 'P06' ((Js $b '__pc.snap()') -eq $snap0) 'Annulla e riapri: pannello identico all apertura'

        # Due tocchi rapidi con la prima risposta lenta: contano le ultime scelte.
        $null = Js $b '__pc.delay=1500;1'
        $null = Js $b "__pc.click('mr','$mr')"; Start-Sleep -Milliseconds 700
        $mr2 = Js $b "__pc.pick('mr',0)"; $null = Js $b "__pc.click('mr','$mr2')"
        Start-Sleep -Milliseconds 1500; $ok = Wait-Total $b; Start-Sleep -Milliseconds 1200
        $d = Read-Diff $b ($q + '&mr=' + $mr + '%7C' + $mr2)
        Assert-Step 'P09' ($ok -and $mr2 -ne '' -and $d.n -eq 0) ('due tocchi rapidi, vince l ultimo: ' + (Say $d))
        }
        'B' {
        # Risposta della prima scelta che arriva dopo la seconda, prima che parta la sua richiesta: non deve dipingere nulla.
        Open-Panel $b $q
        $mr2 = Js $b "__pc.pick('mr',1)"
        $null = Js $b "__pc.gate=1;__pc.click('mr','$mr');1"
        $null = Wait-Js $b '__pc.arrived===1' 30
        $null = Js $b "window.__late=0;__pc.click('mr','$mr2');(function(){var a=__pc.lists(),t0=Date.now(),i=setInterval(function(){if(__pc.lists()!==a)window.__late++;if(Date.now()-t0>=380){clearInterval(i);window.__lateDone=1;}},10);})();__pc.open();1"
        $null = Wait-Js $b 'window.__lateDone===1' 10
        Assert-Step 'P12' ((Js $b 'String(window.__late)') -eq '0') 'una risposta superata non ridipinge il pannello'

        # Rete che non risponde: stesse voci, nessun numero falso, pulsante usabile, scelta ancora toglibile.
        Open-Panel $b $q
        $l0 = Js $b '__pc.lists()'; $snap1 = Js $b '__pc.snap()'
        $null = Js $b '__pc.fail=1;1'
        $null = Js $b "__pc.click('mr','$mr')"; Start-Sleep -Milliseconds 1500
        $txt = Js $b $label; $hid = Js $b '__pc.numbersHidden()'
        $cls = Js $b "document.getElementById('ksCatalogFiltersPanel').className+' richieste '+__pc.calls+' errori rimasti '+__pc.fail+' '+[].filter.call(document.querySelectorAll('#ksCatalogFiltersPanel .ks-facet-list .ks-filter-option small'),function(s){return getComputedStyle(s).visibility!=='hidden';}).length"
        Assert-Step 'P10' ((Js $b '__pc.lists()') -eq $l0 -and $hid -eq 'true' -and $txt -eq 'Mostra risultati') ('rete che non risponde: stesse voci, numeri nascosti ' + $hid + ', pulsante "' + $txt + '" [' + $cls + ']')
        $null = Js $b "__pc.click('mr','$mr')"; Start-Sleep -Milliseconds 700
        Assert-Step 'P13' ((Js $b '__pc.snap()') -eq $snap1 -and (Js $b '__pc.numbersHidden()') -eq 'false') 'tolta la scelta dopo l errore il pannello torna quello dell apertura'
        }
        'C' {
        # Due tipi, poi una marca che ne ha uno solo: l'altro resta con 0 e si puo togliere.
        $none = Js $b "(function(){__pc.none=null;fetch('$q&mr=$mr').then(function(r){return r.text();}).then(function(x){var s={},d=new DOMParser().parseFromString(x,'text/html');[].forEach.call(d.querySelectorAll('#ksCatalogFiltersPanel a[data-ks-batch-key=tp]'),function(a){s[a.getAttribute('data-ks-batch-value')]=1;});var all=[].map.call(document.querySelectorAll('#ksCatalogFiltersPanel a[data-ks-batch-key=tp]'),function(a){return a.getAttribute('data-ks-batch-value');});__pc.none=[all.filter(function(v){return !s[v];})[0],all.filter(function(v){return s[v];})[0]];});return 1;})()"
        $null = Wait-Js $b '!!__pc.none' 40
        $t0 = Js $b '__pc.none[0]'; $t1 = Js $b '__pc.none[1]'
        Open-Panel $b ($q + '&mr=' + $mr)
        $null = Js $b "__pc.click('mr','$mr')"; $null = Wait-Total $b
        foreach ($v in @($t0, $t1)) { $null = Js $b "__pc.click('tp','$v')"; $null = Wait-Total $b }
        $has = Js $b "__pc.click('mr','$mr')"; $ok = Wait-Total $b
        $d = Read-Diff $b ($q + '&mr=' + $mr + '&tp=' + $t0 + '%7C' + $t1)
        $zero = Js $b "(function(){var x=__pc.read()['tp:$t0'];return x?x.n+'/'+x.on:'assente';})()"
        Assert-Step 'P14' ($ok -and $has -eq 'ok' -and $d.n -eq 0 -and $zero -eq '0/true') ('scelta rimasta senza articoli: ' + $zero + ', ' + (Say $d))
        $null = Js $b "__pc.click('tp','$t0')"; $ok = Wait-Total $b
        $d = Read-Diff $b ($q + '&mr=' + $mr + '&tp=' + $t1)
        Assert-Step 'P15' ($ok -and $d.n -eq 0) ('e si puo togliere: ' + (Say $d))
        }
        'D' {
        # Pannello aperto con una marca gia attiva, poi tolta: compaiono i tipi che mancavano e si possono scegliere.
        Open-Panel $b ($q + '&mr=' + $mr)
        $before = [int](Js $b "Object.keys(__pc.read()).length")
        $null = Js $b "__pc.click('mr','$mr')"; $ok = Wait-Total $b
        $after = [int](Js $b "Object.keys(__pc.read()).length")
        $d = Read-Diff $b $q
        Assert-Step 'P07' ($ok -and $after -gt $before -and $d.n -eq 0) ('tolta la marca attiva, valori da ' + $before + ' a ' + $after + ': ' + (Say $d))
        $new = Js $b "(function(){var a=[].slice.call(document.querySelectorAll('#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key=tp]'));return a.length?a[a.length-1].getAttribute('data-ks-batch-value'):'';})()"
        $here = Js $b 'location.href'
        $null = Js $b "__pc.click('tp','$new')"; Start-Sleep -Milliseconds 1500
        if ((Js $b 'String(!!window.__pc)') -ne 'true') { Assert-Step 'P08' $false 'il valore comparso ha cambiato pagina'; return }
        $ok = Wait-Total $b
        $d = Read-Diff $b ($q + '&tp=' + $new)
        Assert-Step 'P08' ($ok -and (Js $b 'location.href') -eq $here -and $d.n -eq 0) ('un valore comparso si sceglie nel pannello senza cambiare pagina: ' + (Say $d))
        # Sezione arrivata dal server: "Mostra tutte (N)" e ricerca lavorano sulle voci nuove, e la ricerca non guarda i numeri.
        $list = ConvertFrom-Json (Js $b "(function(){var s=document.querySelector('#ksCatalogFiltersPanel [data-ks-facet=tp]'),n=s.querySelectorAll('.fieldset-item').length,m=s.querySelector('.ks-facet-more'),i=s.querySelector('.ks-facet-search');function vis(){return [].filter.call(s.querySelectorAll('.fieldset-item'),function(x){return !x.classList.contains('ks-facet-item-hidden');});}if(!m||!i)return JSON.stringify({n:n,ok:false});var t=m.textContent;i.value='25';i.dispatchEvent(new Event('input',{bubbles:true}));var bad=vis().filter(function(x){return x.querySelector('span').textContent.indexOf('25')<0;}).length;i.value='';i.dispatchEvent(new Event('input',{bubbles:true}));m.click();var a=vis().length;m.click();return JSON.stringify({n:n,ok:t==='Mostra tutte ('+n+')'&&a===n,bad:bad,t:t});})()")
        Assert-Step 'P16' ($list.ok -and $list.bad -eq 0) ('elenco nuovo completo: "' + $list.t + '" su ' + $list.n + ' voci, trovate per il solo numero ' + $list.bad)

        $null = Js $b "document.querySelector('#ksCatalogFiltersPanel [data-ks-batch-apply]').click();1"
        $ok = Wait-Js $b ("location.search.indexOf('tp=" + $new + "')>=0&&!KeepStoreCatalogLive.busy") 30; Start-Sleep -Milliseconds 400
        $d = Read-Diff $b ($q + '&tp=' + $new)
        Assert-Step 'P11' ($ok -and $d.n -eq 0) ('Mostra risultati applica e il pannello nuovo e quello del server: ' + (Say $d))
        }
        'E' {
        # Schermo largo col pannello aperto: la colonna del computer torna quella della pagina.
        Open-Panel $b $q
        $l0 = Js $b '__pc.lists()'; $s0 = Js $b '__pc.plain()'
        $null = Js $b "__pc.click('mr','$mr')"; $null = Wait-Total $b
        $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 1366; height = 900; deviceScaleFactor = 1; mobile = $false }
        $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 10 }   # forza un fotogramma: una scheda nascosta non segnala il cambio di larghezza
        $null = Wait-Js $b "!document.body.classList.contains('ks-catalog-filters-open')" 10
        $l1 = Js $b '__pc.lists()'; $s1 = Js $b '__pc.plain()'
        Assert-Step 'P17' ((Js $b '__pc.lists()') -eq $l0 -and (Js $b '__pc.plain()') -eq $s0 -and (Js $b "String(document.querySelectorAll('#ksCatalogFiltersPanel a[role=checkbox]').length)") -eq '0') ('oltre 1200 px la colonna filtri torna quella della pagina: voci ' + $l0.Length + '/' + $l1.Length + ', numeri ' + $s0.Length + '/' + $s1.Length)

        # Valore scelto in fondo al pannello: gli elenchi sopra si accorciano e il valore resta dov'era.
        $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 390; height = 844; deviceScaleFactor = 1; mobile = $true }
        Open-Panel $b $q
        $tp = Js $b "(function(){var a=[].filter.call(document.querySelectorAll('#ksCatalogFiltersPanel a.ks-filter-option[data-ks-batch-key=tp]'),function(x){return x.getClientRects().length;}),x=a[a.length-1];x.scrollIntoView({block:'start'});return x.getAttribute('data-ks-batch-value');})()"
        $null = Js $b "__pc.click('tp','$tp')"; $ok = Wait-Total $b
        $dy = [double](Js $b "Math.abs(document.querySelector('#ksCatalogFiltersPanel a[data-ks-batch-key=tp][data-ks-batch-value=`"$tp`"]').getBoundingClientRect().top-__pc.y)")
        Assert-Step 'P18' ($ok -and $dy -le 1) ('elenchi sopra piu corti, valore toccato fermo: spostamento ' + [Math]::Round($dy, 1) + ' px')
        }
        }
    } catch { Assert-Step ('X' + $Name) $false ('errore dello scenario: ' + $_.Exception.Message) } finally { Stop-KsBrowser $b }
}

if ($Group) { Invoke-Scenario $Group; if ($fail) { exit 1 }; exit 0 }

# Ogni gruppo e un processo a parte con il suo browser; al massimo quattro insieme.
# Il file di uscita puo essere ancora tenuto aperto dal browser figlio che si sta chiudendo: si legge in condivisione.
function Read-Shared([string]$path) {
    $s = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite,Delete')
    try { return (New-Object IO.StreamReader($s)).ReadToEnd() } finally { $s.Dispose() }
}
function Invoke-Groups([object[]]$jobs) {
    $queue = New-Object Collections.Queue; foreach ($j in $jobs) { $queue.Enqueue($j) }
    $running = @(); $done = @()
    while ($queue.Count -or $running.Count) {
        while ($queue.Count -and $running.Count -lt 4) {
            $j = $queue.Dequeue(); $out = [IO.Path]::GetTempFileName()
            $a = '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "' + $PSCommandPath + '" -Group ' + $j.group
            if ($Inject -or $j.mutant) { $a += ' -Inject' }
            if ($j.mutant) { $a += ' -Mutant ' + $j.mutant }
            $p = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $a -RedirectStandardOutput $out -WindowStyle Hidden -PassThru
            $null = $p.Handle
            $running += @{ job = $j; p = $p; out = $out }
        }
        Start-Sleep -Milliseconds 300
        foreach ($r in @($running | Where-Object { $_.p.HasExited })) {
            $done += @{ job = $r.job; code = $r.p.ExitCode; text = (Read-Shared $r.out) }
            Remove-Item -LiteralPath $r.out -Force -ErrorAction SilentlyContinue
        }
        $running = @($running | Where-Object { -not $_.p.HasExited -or (Test-Path -LiteralPath $_.out) })
    }
    return $done
}

if (-not $Inject) {
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
    $repoBytes = @{}; $siteBytes = @{}
    foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)); $siteBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)) }
    function Write-Site([string]$rel, [byte[]]$bytes) {
        $p = Join-Path $SitePath $rel
        if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
    }
    function Sync-Site { foreach ($f in $files) { Write-Site $f $repoBytes[$f] } }
}
try {
    if (-not $Inject) { Sync-Site; try { $null = Invoke-WebRequest -Uri ($base + '/articoli.aspx?q=cuffie') -UseBasicParsing -TimeoutSec 280 } catch { } }
    foreach ($r in @(Invoke-Groups @('A', 'B', 'C', 'D', 'E' | ForEach-Object { @{ group = $_; mutant = '' } }) | Sort-Object { $_.job.group })) {
        $lines = @($r.text -split "`r?`n" | Where-Object { $_ -match '^(OK|FAIL) +(P|X)' })
        $lines | ForEach-Object { Write-Host $_ }
        $checks += $lines.Count; $fail += @($lines | Where-Object { $_ -like 'FAIL*' }).Count
        if ($lines.Count -lt 2) { Assert-Step ('G' + $r.job.group) $false ('gruppo senza esiti, uscita ' + $r.code) }
    }
    if ($Mutants) {
        $todo = @($mutantList | Where-Object { -not $MutantFilter -or $_.id -eq $MutantFilter })
        foreach ($r in @(Invoke-Groups @($todo | ForEach-Object { @{ group = $_.group; mutant = $_.id } }) | Sort-Object { $_.job.mutant })) {
            $mu = $mutantList | Where-Object { $_.id -eq $r.job.mutant }
            Assert-Step $mu.id ($r.text -match ('FAIL ' + $mu.expect + ' ')) ('mutazione presa da ' + $mu.expect)
        }
    }
} finally {
    if (-not $Inject) { foreach ($f in $files) { Write-Site $f $siteBytes[$f] } }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CATALOG_FILTERS_PANEL_COUNTS_FAIL'; exit 1 }
Write-Host 'CATALOG_FILTERS_PANEL_COUNTS_PASS'
