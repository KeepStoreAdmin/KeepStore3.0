[CmdletBinding()]
param(
    [switch]$Lab,
    [string]$LabBase = 'https://www.taikun.it:18843/',
    [string]$LabHost = 'www.taikun.it'
)

# HOME-AI-GUIDE-2A. Guida "Scegli per caratteristiche" (search_suggest.aspx mode=guided2): la famiglia dei prodotti e
# Settore/Categoria/Tipologia (Gruppo e Sottogruppo del gestionale sono caratteristiche: CPU, pollici, Wi-Fi), quindi in una
# tipologia la guida fa la domanda; se il pool mescola tipologie il server propone al massimo 6 tipi (typeChoices, verificati con
# l'albero del catalogo) e il browser li manda come ct/tp, solo in guided2 e azzerati quando cambiano ricerca, reparto o modalita.
# HOME-AI-GUIDE-2B: Gruppo e Sottogruppo del gestionale diventano gli attributi "Caratteristica" e "Altra caratteristica" (campi del
# catalogo, etichette riservate, valori accettati dal browser); il comportamento e provato dal banco (CF01-CF14), qui sorgente e LAB.
# Senza parametri: controlli sul sorgente e mutanti. Con -Lab: risposte del sito LAB e percorso nel browser (HOME 390 px).
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fails = New-Object 'System.Collections.Generic.List[string]'
function Report([string]$Id, [bool]$Ok, [string]$Text) {
    if ($Ok) { Write-Host ('  ok   ' + $Id + ' ' + $Text) } else { Write-Host ('  FAIL ' + $Id + ' ' + $Text); $fails.Add($Id) }
}
function Get-VbBlock([string]$Text, [string]$Header, [string]$End) {
    $m = [regex]::Match($Text, '(?s)' + [regex]::Escape($Header) + '.*?\r?\n    End ' + $End)
    if ($m.Success) { return $m.Value } else { return '' }
}

function Find-SourceProblems([string]$Kn, [string]$Ss, [string]$Js) {
    $p = New-Object 'System.Collections.Generic.List[string]'
    $fam = Get-VbBlock $Kn 'Private Shared Function Family(' 'Function'
    if ($fam -notmatch '\{"SettoriId", "CategorieId", "TipologieId"\}' -or $fam -match 'GruppiId|SottoGruppiId') { $p.Add('S1 famiglia non a 3 livelli (Settore/Categoria/Tipologia)') }
    if ($fam -notmatch 'Math\.Max\(0, IntegerField\(row, field, 0\)\)') { $p.Add('S2 valori <= 0 non portati a 0') }
    $def = Get-VbBlock $Kn 'Private Shared Function CreateDefinition(' 'Function'
    if ($def -notmatch 'family\.Split\("/"c\)\.Any\(Function\(part\) part = "0"\)') { $p.Add('S3 famiglia sconosciuta controllata solo in testa') }
    $res = Get-VbBlock $Kn 'Public Shared Function RestoreCriterionDefinition(' 'Function'
    if ($res -notmatch [regex]::Escape('Rx("^[0-9]+/[0-9]+/[0-9]+$")')) { $p.Add('S4 ricevute con famiglia non a 3 parti') }
    if ($Kn -notmatch 'CurrentPolicyVersion As String = "ks-attributes-1c\.3"') { $p.Add('S5 versione della policy non cambiata') }
    $tc = Get-VbBlock $Ss 'Private Function Guided2TypeChoices(' 'Function'
    if ($tc -notmatch 'CatalogTaxonomyResolver\.Resolve\(' -or $tc -notmatch '\.Take\(6\)' -or $tc -notmatch 'IsCoherent') { $p.Add('S6 scelte del tipo senza resolver o senza limite 6') }
    if ($Ss -notmatch '\{"typeChoices", typeChoices\}') { $p.Add('S7 typeChoices assente dal payload') }
    if ($Js -notmatch [regex]::Escape("!/^\d+\/\d+\/\d+$/.test(source.family)")) { $p.Add('S8 browser: famiglia non a 3 parti') }
    if ($Js -notmatch [regex]::Escape("meta.criteria.ct !== (type ? type.ct : 0) || meta.criteria.tp !== (type ? type.tp : 0)")) { $p.Add('S9 browser: ct/tp della risposta non confrontati col tipo scelto') }
    if ($Js -notmatch [regex]::Escape("advisor.type=null;advisor.criteria=[];advisor.skipped=[];advisor.receipts={};clearAdvisorInputs();renderAdvisorCriteria();")) { $p.Add('S10 browser: tipo non azzerato al cambio di ricerca o reparto') }
    if ($Js -notmatch [regex]::Escape("function requestURL(b, paths) {") -or ([regex]::Match($Js, '(?s)function requestURL\(b, paths\) \{.*?\n  \}').Value -cmatch "'ct'|'tp'|type")) { $p.Add('S11 modalita guidata v1 con ct/tp') }
    if ($Kn -notmatch [regex]::Escape('New String() {"Caratteristica", "GruppiDescrizione", "GruppiId"}') -or $Kn -notmatch [regex]::Escape('New String() {"Altra caratteristica", "SottogruppiDescrizione", "SottoGruppiId"}')) { $p.Add('S12 Gruppo/Sottogruppo non sono campi del catalogo') }
    if ((Get-VbBlock $Kn 'Public Shared Function Build(' 'Function') -notmatch [regex]::Escape('pairs.RemoveAll(Function(item) CatalogFieldFor(NormalizeLabel(item.Label)).Length > 0)')) { $p.Add('S13 etichette riservate lette dalle descrizioni') }
    if ($Js -notmatch [regex]::Escape("'MarcheDescrizione','GruppiDescrizione','SottogruppiDescrizione'")) { $p.Add('S14 browser: campi Gruppo/Sottogruppo rifiutati') }
    return , $p
}

if (-not $Lab) {
    $kn = [IO.File]::ReadAllText((Join-Path $root 'App_Code/KeepStoreShoppingKnowledge.vb'))
    $ss = [IO.File]::ReadAllText((Join-Path $root 'search_suggest.aspx.vb'))
    $js = [IO.File]::ReadAllText((Join-Path $root 'Public/assets/keepstore/js/ks-shopping-guide.js'))
    $found = Find-SourceProblems $kn $ss $js
    foreach ($x in $found) { Report 'SRC' $false $x }
    if ($found.Count -eq 0) {
        Report 'SRC' $true 'sorgente: famiglia a 3 livelli, zero ovunque, ricevute, versione, scelte col resolver, browser, campi del catalogo'
        $mutants = @(
            @{ Id = 'MT1_FAMIGLIA_5_LIVELLI'; K = $kn.Replace('{"SettoriId", "CategorieId", "TipologieId"}', '{"SettoriId", "CategorieId", "TipologieId", "GruppiId", "SottoGruppiId"}'); S = $ss; J = $js },
            @{ Id = 'MT2_ZERO_SOLO_IN_TESTA'; K = $kn.Replace('family.Split("/"c).Any(Function(part) part = "0")', 'family.StartsWith("0/", StringComparison.Ordinal)'); S = $ss; J = $js },
            @{ Id = 'MT3_SCELTE_SENZA_RESOLVER'; K = $kn; S = $ss.Replace('CatalogTaxonomyResolver.Resolve(', 'CatalogTaxonomyResolverDisabled('); J = $js },
            @{ Id = 'MT4_TIPO_NON_AZZERATO'; K = $kn; S = $ss; J = $js.Replace('advisor.type=null;advisor.criteria=[];advisor.skipped=[];advisor.receipts={};clearAdvisorInputs();renderAdvisorCriteria();', 'advisor.criteria=[];advisor.skipped=[];advisor.receipts={};clearAdvisorInputs();renderAdvisorCriteria();') },
            @{ Id = 'MT5_CT_TP_NON_CONTROLLATI'; K = $kn; S = $ss; J = $js.Replace('meta.criteria.ct !== (type ? type.ct : 0) || meta.criteria.tp !== (type ? type.tp : 0)', 'false') },
            @{ Id = 'MT6_GRUPPO_NON_LETTO'; K = $kn.Replace('New String() {"Caratteristica", "GruppiDescrizione", "GruppiId"},', ''); S = $ss; J = $js },
            @{ Id = 'MT7_RISERVATE_DALLE_DESCRIZIONI'; K = $kn.Replace('pairs.RemoveAll(Function(item) CatalogFieldFor(NormalizeLabel(item.Label)).Length > 0)', ''); S = $ss; J = $js },
            @{ Id = 'MT8_BROWSER_SENZA_CAMPI'; K = $kn; S = $ss; J = $js.Replace("'GruppiDescrizione','SottogruppiDescrizione',", '') }
        )
        foreach ($m in $mutants) {
            if ($m.K -eq $kn -and $m.S -eq $ss -and $m.J -eq $js) { Report $m.Id $false 'mutante non applicato'; continue }
            Report $m.Id ((Find-SourceProblems $m.K $m.S $m.J).Count -gt 0) 'scoperto dal controllo del sorgente'
        }
    }
    if ($fails.Count -gt 0) { Write-Host ('GUIDE_FAMILY FAIL (' + $fails.Count + ')'); exit 1 }
    Write-Host 'GUIDE_FAMILY PASS'
    exit 0
}

. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$b = Start-KsBrowser -LoopbackHosts $LabHost -Width 1280 -Height 900
try {
    Open-KsUrl $b $LabBase
    function Get-G2([string]$Query, [string]$Receipts = '') {
        $url = $LabBase + 'search_suggest.aspx?mode=guided2&limit=6&' + $Query
        $hdr = '{}'
        if ($Receipts -ne '') { $hdr = '{"X-KeepStore-Advisor-Criteria":' + (ConvertTo-Json $Receipts -Compress) + '}' }
        $js = '(async function(){var r=await fetch(' + (ConvertTo-Json $url -Compress) + ',{credentials:"same-origin",headers:' + $hdr + '});var j=null;try{j=await r.json();}catch(e){}return JSON.stringify({s:r.status,j:j&&j.guided?{guided:j.guided,n:(j.suggestions||[]).length}:null});})()'
        # Solo i metadati: le schede hanno TCId e tcId, che ConvertFrom-Json di PowerShell 5.1 rifiuta come chiavi doppie.
        $raw = Invoke-KsJs $b $js | ConvertFrom-Json
        return [pscustomobject]@{ s = $raw.s; j = $raw.j }
    }
    function Has([object]$O, [string]$Name) { return ($null -ne $O) -and ($O.PSObject.Properties.Name -contains $Name) }
    $none = '&criteria=%5B%5D&skipped=%5B%5D'

    # L1-L2: in una tipologia la guida fa la domanda (oggi: tassonomia richiesta per Gruppo/Sottogruppo)
    foreach ($c in @(@{ Id = 'L1_notebook_tp58'; Q = 'q=&st=2&ct=9&tp=58' }, @{ Id = 'L2_monitor_tp77'; Q = 'q=monitor&st=2&ct=10&tp=77' })) {
        $r = Get-G2 ($c.Q + $none)
        $g = $null; if (Has $r.j 'guided') { $g = $r.j.guided }
        $ok = ($r.s -eq 200) -and ($null -ne $g) -and (Has $g 'typeChoices') -and (-not $g.taxonomyRequired) -and ($null -ne $g.question) -and (Has $g 'typeChoices') -and (@($g.typeChoices).Count -eq 0)
        $lbl = ''; if ($ok) { $lbl = ($g.attributes | Where-Object { $_.id -eq $g.question.attributeId } | Select-Object -First 1).label }
        Report $c.Id ($ok -and @('Marca', 'Caratteristica', 'Altra caratteristica') -contains $lbl) ('HTTP ' + $r.s + ', tassonomia ' + $(if ($g) { $g.taxonomyRequired } else { '-' }) + ', domanda "' + $lbl + '": ' + $(if ($ok) { $g.question.label } else { '' }))
        if ($c.Id -eq 'L1_notebook_tp58' -and $ok) { $q1 = $g; $q1query = $c.Q }
    }
    # L3: pool misto -> al massimo 6 tipi, i tipi dei prodotti chiesti prima degli accessori (sul LAB Notebook 15.xx fra i primi 2, alimentatori dopo), id positivi, nomi distinti
    $r = Get-G2 ('q=notebook' + $none)
    $g = $null; if (Has $r.j 'guided') { $g = $r.j.guided }
    $ch = @(); if ((Has $g 'typeChoices')) { $ch = @($g.typeChoices) }
    $labels = @($ch | ForEach-Object { $_.label })
    $okL3 = ($r.s -eq 200) -and ($null -ne $g) -and $g.taxonomyRequired -and $ch.Count -ge 1 -and $ch.Count -le 6 -and
        (@($ch | Select-Object -First 2 | Where-Object { $_.st -eq 2 -and $_.ct -eq 9 -and $_.tp -eq 58 }).Count -eq 1) -and -not ($ch[0].label -match 'Alimentatori') -and
        (@($ch | Where-Object { $_.st -le 0 -or $_.ct -le 0 -or $_.tp -le 0 -or $_.count -lt 1 }).Count -eq 0) -and
        (@($labels | Select-Object -Unique).Count -eq $labels.Count)
    Report 'L3_scelte_tipo' $okL3 ('notebook: ' + $ch.Count + ' tipi: ' + (($ch | ForEach-Object { $_.label + ' ' + $_.count }) -join ' | '))
    # L4: ogni scelta e accettata dal server (coerente con l'albero del catalogo)
    $bad = @()
    foreach ($c in $ch) {
        $r4 = Get-G2 ('q=notebook&st=' + $c.st + '&ct=' + $c.ct + '&tp=' + $c.tp + $none)
        if ($r4.s -ne 200 -or (Has $r4.j.guided 'typeChoices') -and @($r4.j.guided.typeChoices).Count -ne 0) { $bad += ($c.st, $c.ct, $c.tp -join '/') }
    }
    Report 'L4_scelte_accettate' ($ch.Count -gt 0 -and $bad.Count -eq 0) ('scelte rifiutate: ' + ($bad -join ', '))
    # L5-L6: catena incoerente rifiutata; modalita v1 senza ct
    $r = Get-G2 ('q=notebook&st=2&ct=10&tp=58' + $none)
    Report 'L5_incoerente_400' ($r.s -eq 400) ('st=2 ct=10 tp=58: HTTP ' + $r.s)
    $u = $LabBase + 'search_suggest.aspx?mode=guided&limit=6&q=notebook&ct=9'
    $s6 = Invoke-KsJs $b ('(async function(){var r=await fetch(' + (ConvertTo-Json $u -Compress) + ',{credentials:"same-origin"});return r.status;})()')
    Report 'L6_v1_senza_ct' ([int]$s6 -eq 400) ('guided v1 con ct: HTTP ' + $s6)
    # L7: risposta alla domanda con la ricevuta
    if ($null -ne (Get-Variable q1 -ErrorAction SilentlyContinue)) {
        $att = $q1.attributes | Where-Object { $_.id -eq $q1.question.attributeId } | Select-Object -First 1
        $crit = '[{"attributeId":"' + $att.id + '","operator":"eq","value":' + (ConvertTo-Json $q1.question.options[0].value -Compress) + ',"priority":"soft"}]'
        $rc = '[{"attributeId":"' + $att.id + '","receipt":"' + $att.receipt + '"}]'
        $r = Get-G2 ($q1query + '&criteria=' + [Uri]::EscapeDataString($crit) + '&skipped=%5B%5D') $rc
        $okL7 = $r.s -eq 200 -and @($r.j.guided.criteria.attributes).Count -eq 1 -and $r.j.guided.eligibleCount -ge 1
        Report 'L7_risposta' $okL7 ('risposta "' + $q1.question.options[0].value + '": HTTP ' + $r.s)
    } else { Report 'L7_risposta' $false 'nessuna domanda da L1' }
    # L8-L9 (2B): nel monitor (tp 77) e nel notebook (tp 58) le caratteristiche del gestionale sono attributi approvati con piu valori;
    # la risposta a "Caratteristica" con la ricevuta e accettata. L10: misura dei mouse (tp 32), solo informativa.
    foreach ($c in @(@{ Id = 'L8_monitor_caratteristiche'; Q = 'q=monitor&st=2&ct=10&tp=77' }, @{ Id = 'L8_notebook_caratteristiche'; Q = 'q=&st=2&ct=9&tp=58' })) {
        $r = Get-G2 ($c.Q + $none)
        $g = $null; if (Has $r.j 'guided') { $g = $r.j.guided }
        $ca = @(); if ($g) { $ca = @($g.attributes | Where-Object { @('Caratteristica', 'Altra caratteristica') -contains $_.label }) }
        $okL8 = $r.s -eq 200 -and $ca.Count -eq 2 -and @($ca | Where-Object { $_.risk -ne 'low' -or $_.origin -ne 'catalog-field' -or @($_.observedValues).Count -lt 2 }).Count -eq 0
        Report $c.Id $okL8 ('HTTP ' + $r.s + ': ' + (($ca | ForEach-Object { $_.label + ' [' + (@($_.observedValues) -join ' | ') + '] copertura ' + $_.coverage }) -join '; '))
        if ($c.Id -eq 'L8_monitor_caratteristiche' -and $okL8) {
            $att = $ca | Where-Object { $_.label -eq 'Caratteristica' } | Select-Object -First 1
            $crit = '[{"attributeId":"' + $att.id + '","operator":"eq","value":' + (ConvertTo-Json @($att.observedValues)[0] -Compress) + ',"priority":"soft"}]'
            $rc = '[{"attributeId":"' + $att.id + '","receipt":"' + $att.receipt + '"}]'
            $r9 = Get-G2 ($c.Q + '&criteria=' + [Uri]::EscapeDataString($crit) + '&skipped=%5B%5D') $rc
            Report 'L9_risposta_caratteristica' ($r9.s -eq 200 -and @($r9.j.guided.criteria.attributes).Count -eq 1) ('risposta "' + @($att.observedValues)[0] + '": HTTP ' + $r9.s)
        }
    }
    $r = Get-G2 ('q=mouse&st=2&ct=7&tp=32' + $none)
    $g = $null; if (Has $r.j 'guided') { $g = $r.j.guided }
    $mg = $null; if ($g) { $mg = $g.attributes | Where-Object { $_.label -eq 'Caratteristica' } | Select-Object -First 1 }
    Write-Host ('  info L10_mouse analizzati ' + $(if ($g) { $g.analyzedCount } else { '-' }) + ', Caratteristica ' + $(if ($mg) { '[' + (@($mg.observedValues) -join ' | ') + '] copertura ' + $mg.coverage } else { 'assente' }) + ', domanda ' + $(if ($g -and $g.question) { $g.question.label } else { 'nessuna' }))

    # W: percorso nel browser a 390 px (guida -> tipo -> domanda -> risposta -> risultati; cambio ricerca e modalita)
    [void](Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 390; height = 844; deviceScaleFactor = 1; mobile = $true })
    Open-KsUrl $b $LabBase
    [void](Invoke-KsJs $b '(function(){window.__ksUrls=[];var f=window.fetch;window.fetch=function(u,o){window.__ksUrls.push(String(u));return f.apply(this,arguments);};return "OK";})()')
    function Wait-For([string]$Expr, [int]$Seconds = 20) {
        $t = [DateTime]::UtcNow.AddSeconds($Seconds)
        while ([DateTime]::UtcNow -lt $t) { if ((Invoke-KsJs $b ('(function(){try{return !!(' + $Expr + ');}catch(e){return false;}})()')) -eq $true) { return $true }; Start-Sleep -Milliseconds 300 }
        return $false
    }
    Invoke-KsClick $b '[data-ks-guide-mode="guided2"]' -NoWait
    Set-KsValue $b '#ksGuideQuery' 'notebook'
    Invoke-KsClick $b '[data-ks-guide-prepare]' -NoWait
    $w1 = Wait-For 'document.querySelector("[data-ks-advisor-type=\"2/9/58\"]")'
    Report 'W1_tipo_proposto' $w1 ('pulsante del tipo Notebook (2/9/58) visibile' + $(if ($w1) { '' } else { ': stato "' + (Get-KsText $b '[data-ks-guide-status]') + '"' }))
    if ($w1) {
        Invoke-KsClick $b '[data-ks-advisor-type="2/9/58"]' -NoWait
        $w2 = Wait-For 'document.querySelector("[data-ks-advisor-option]")'
        $chip = Invoke-KsJs $b '(function(){var c=document.querySelector("[data-ks-advisor-type-chip]");return c?c.textContent:"";})()'
        $last = Invoke-KsJs $b '(function(){return window.__ksUrls[window.__ksUrls.length-1]||"";})()'
        Report 'W2_domanda_dopo_tipo' ($w2 -and $chip -match 'Tipo:' -and $last -match 'mode=guided2' -and $last -match 'ct=9' -and $last -match 'tp=58') ('domanda visibile, pillola "' + $chip + '", richiesta ' + $last.Substring([Math]::Max(0, $last.IndexOf('?'))))
        if ($w2) {
            $n0 = [int](Invoke-KsJs $b 'window.__ksUrls.length')
            [void](Invoke-KsJs $b '(function(){var s=document.querySelector("[data-ks-guide-status]");s.textContent="";return "OK";})()')
            Invoke-KsClick $b '[data-ks-advisor-option]' -NoWait
            $w3 = Wait-For ('window.__ksUrls.length>' + $n0 + '&&/Selezione aggiornata/.test(document.querySelector("[data-ks-guide-status]").textContent)&&document.querySelectorAll("[data-ks-guide-results] a.ks-guide-product-link").length>0')
            $last = Invoke-KsJs $b '(function(){return window.__ksUrls[window.__ksUrls.length-1]||"";})()'
            Report 'W3_risposta_risultati' ($w3 -and $last -match 'criteria=%5B%7B' -and $last -match 'tp=58') ('risposta inviata con il tipo, risultati mostrati (' + $(if ($w3) { 'si' } else { 'no: stato "' + (Get-KsText $b '[data-ks-guide-status]') + '", richieste ' + (Invoke-KsJs $b 'window.__ksUrls.length') }) + ')')
        }
        # W4: nuova ricerca -> tipo azzerato (nessun ct/tp, nessuna pillola)
        $n0 = [int](Invoke-KsJs $b 'window.__ksUrls.length')
        Set-KsValue $b '#ksGuideQuery' 'monitor'
        Invoke-KsClick $b '[data-ks-guide-prepare]' -NoWait
        [void](Wait-For ('window.__ksUrls.length>' + $n0))
        [void](Wait-For 'document.querySelector("[data-ks-guide-status]").textContent.length>0')
        Start-Sleep -Milliseconds 800
        $last = Invoke-KsJs $b '(function(){return window.__ksUrls[window.__ksUrls.length-1]||"";})()'
        $chip = Invoke-KsJs $b '(function(){return !!document.querySelector("[data-ks-advisor-type-chip]");})()'
        Report 'W4_nuova_ricerca_azzera' ($last -match 'q=monitor' -and $last -notmatch '[?&](ct|tp)=' -and $chip -eq $false) ('richiesta ' + $last.Substring([Math]::Max(0, $last.IndexOf('?'))))
        # W7 (2B): tipo Monitor -> la risposta con i campi Gruppo/Sottogruppo e accettata dal browser e mostra la domanda
        $w7 = Wait-For 'document.querySelector("[data-ks-advisor-type=\"2/10/77\"]")' 10
        if ($w7) { Invoke-KsClick $b '[data-ks-advisor-type="2/10/77"]' -NoWait; $w7 = Wait-For 'document.querySelector("[data-ks-advisor-option]")' }
        $qtext = Invoke-KsJs $b '(function(){var o=document.querySelector("[data-ks-advisor-option]");var q=o&&o.closest(".ks-guide-question");return q?q.textContent.replace(/\s+/g," ").slice(0,140):"";})()'
        Report 'W7_monitor_domanda' $w7 ('domanda nel browser: "' + $qtext + '"' + $(if ($w7) { '' } else { ', stato "' + (Get-KsText $b '[data-ks-guide-status]') + '"' }))
        # W5: torna alla guida v1 -> mai ct/tp
        $n0 = [int](Invoke-KsJs $b 'window.__ksUrls.length')
        Invoke-KsClick $b '[data-ks-guide-mode="guided"]' -NoWait
        Start-Sleep -Milliseconds 500
        Set-KsValue $b '#ksGuideQuery' 'notebook'
        Invoke-KsClick $b '[data-ks-guide-prepare]' -NoWait
        [void](Wait-For ('window.__ksUrls.length>' + $n0))
        $urls = @(Invoke-KsJs $b ('JSON.stringify(window.__ksUrls.slice(' + $n0 + '))') | ConvertFrom-Json)
        $v1 = @($urls | Where-Object { $_ -match 'mode=guided(&|$)' })
        Report 'W5_v1_senza_tipo' ($v1.Count -ge 1 -and @($v1 | Where-Object { $_ -match '[?&](ct|tp)=' }).Count -eq 0) ('richieste v1: ' + $v1.Count)
    }
    $sw = Invoke-KsJs $b 'document.documentElement.scrollWidth'
    Report 'W6_larghezza' ([int]$sw -le 390) ('scrollWidth ' + $sw + ' a 390 px')
} finally { Stop-KsBrowser $b }
if ($fails.Count -gt 0) { Write-Host ('GUIDE_FAMILY_LAB FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'GUIDE_FAMILY_LAB PASS'
