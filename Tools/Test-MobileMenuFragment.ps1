# SITE-PERF-2B3: phone catalog menu in two parts. The page carries only the sector links (also without JavaScript); the whole
# tree comes from catalog-menu.ashx?m=1 with its own version. Compiles the real renderer on a synthetic tree and checks markup,
# path rule, versions; checks statically the handler, the header and the script guards. ASCII only (PS 5.1).
param([string]$Root = '')
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
Add-Type -AssemblyName System.Web
function Read-Src($rel) { [IO.File]::ReadAllText((Join-Path $Root $rel)) }
$provider = Read-Src 'App_Code/CatalogMenuProvider.vb'
$i = $provider.IndexOf('Public Class CatalogMenuSector'); $j = $provider.IndexOf('End Class', $provider.IndexOf('Public Class CatalogMenuNode')) + 9
$model = "Imports System`r`nImports System.Collections.Generic`r`n" + $provider.Substring($i, $j - $i)
$runner = @'
Imports System
Imports System.Collections.Generic
Public Class MenuRunner
    Public Shared Function Tree() As List(Of CatalogMenuSector)
        Dim list As New List(Of CatalogMenuSector)()
        Dim s1 As New CatalogMenuSector With {.Id = 5, .Descrizione = "Casa & Ufficio", .ImgUrl = "img/s5.png", .DefaultUrl = "articoli.aspx?st=5"}
        Dim c1 As New CatalogMenuCategory With {.Id = 51, .SettoriId = 5, .Descrizione = "Cavi", .DefaultUrl = "articoli.aspx?st=5&ct=51"}
        c1.Children.Add(New CatalogMenuNode With {.Id = 511, .ParentId = 51, .Descrizione = "USB <C>", .DefaultUrl = "articoli.aspx?st=5&ct=51&tp=511"})
        c1.Children.Add(New CatalogMenuNode With {.Id = 512, .ParentId = 51, .Descrizione = "HDMI", .DefaultUrl = "articoli.aspx?st=5&ct=51&tp=512"})
        Dim c2 As New CatalogMenuCategory With {.Id = 52, .SettoriId = 5, .Descrizione = "Carta", .DefaultUrl = "articoli.aspx?st=5&ct=52"}
        s1.Categories.Add(c1) : s1.Categories.Add(c2)
        Dim s2 As New CatalogMenuSector With {.Id = 7, .Descrizione = "Regali", .ImgUrl = "", .DefaultUrl = "articoli.aspx?st=7"}
        list.Add(s1) : list.Add(s2)
        Return list
    End Function
    Public Shared Function Scope(ByVal s As Integer, ByVal c As Integer, ByVal t As Integer) As CatalogTaxonomyContext
        Return New CatalogTaxonomyContext With {.SectorId = s, .CategoryId = c, .TipologyId = t}
    End Function
    Public Shared Function Links(ByVal s As Integer, ByVal c As Integer, ByVal t As Integer) As String
        Return CatalogMegaMenuRenderer.RenderMobileSectorLinks(Tree(), Scope(s, c, t), "/catalog-menu.ashx?m=1&v=x")
    End Function
    Public Shared Function TreeHtml() As String
        Return CatalogMegaMenuRenderer.RenderMobileTree(Tree())
    End Function
    Public Shared Function Versions() As String
        Dim t As List(Of CatalogMenuSector) = Tree()
        Return CatalogMegaMenuRenderer.GetMobileTree(t).Version & "|" & CatalogMegaMenuRenderer.GetPanels(t).Version & "|" & CatalogMegaMenuRenderer.GetMobileTree(t).Version
    End Function
    Public Shared Function VersionAfterRename() As String
        Dim t As List(Of CatalogMenuSector) = Tree()
        t(0).Categories(0).Children(1).Descrizione = "HDMI 2"
        Return CatalogMegaMenuRenderer.GetMobileTree(t).Version
    End Function
    Public Shared Function State(ByVal s As Integer, ByVal c As Integer, ByVal t As Integer, ByVal kind As String, ByVal role As String) As String
        Dim data As List(Of CatalogMenuSector) = Tree()
        Dim item As Object = data(0)
        If kind = "c" Then item = data(0).Categories(0)
        If kind = "t" Then item = data(0).Categories(0).Children(0)
        Return CatalogMegaMenuRenderer.MobilePathState(Scope(s, c, t), item, role)
    End Function
End Class
'@
$p = New-Object CodeDom.Compiler.CompilerParameters
$p.GenerateInMemory = $true
$p.CompilerOptions = '/optionInfer+ /optionExplicit+ /optionStrict- /imports:Microsoft.VisualBasic,System'
@('System.dll', 'System.Core.dll', 'System.Web.dll') | ForEach-Object { [void]$p.ReferencedAssemblies.Add($_) }
$tax = Read-Src 'App_Code/CatalogTaxonomyResolver.vb'
$ti = $tax.IndexOf('Public NotInheritable Class CatalogTaxonomyContext'); $tj = $tax.IndexOf('    Public ReadOnly Property MostSpecificName', $ti)
$context = "Imports System`r`n" + $tax.Substring($ti, $tj - $ti) + "End Class`r`n"
$sources = @($model, $context, (Read-Src 'App_Code/CatalogMegaMenuRenderer.vb'), $runner)
$r = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]$sources)
if ($r.Errors.HasErrors) { throw (($r.Errors | Where-Object { -not $_.IsWarning } | ForEach-Object { 'line ' + $_.Line + ': ' + $_.ErrorText }) -join '; ') }
$R = $r.CompiledAssembly.GetType('MenuRunner')
$fail = 0; $n = 0
function Check($name, $ok) { $script:n++; if ($ok) { "PASS $name" } else { $script:fail++; "FAIL $name" } }
function Count($text, $pattern) { ([regex]::Matches($text, $pattern)).Count }

# page list
$none = $R::Links(0, 0, 0)
Check 'pagina: un elenco con l''indirizzo dell''albero' ((Count $none "<ul class=""sub-nav-menu ks-mobile-catalog-list"" data-ks-menu-src='/catalog-menu.ashx\?m=1&amp;v=x'>") -eq 1)
Check 'pagina: un link per settore, nessun pulsante' ((Count $none 'ks-mobile-sector-item') -eq 2 -and (Count $none '<a class="sub-nav-link ks-mobile-direct-link"') -eq 2 -and $none -notmatch '<button')
Check 'pagina: nessuna categoria o tipologia' ($none -notmatch 'Cavi|HDMI|ks-mobile-category')
Check 'pagina: nome codificato e immagine o segnaposto' ($none.Contains('Casa &amp; Ufficio') -and $none.Contains("<img src='img/s5.png'") -and $none.Contains("ks-mobile-nav-media is-empty"))
Check 'pagina senza percorso: nessun attributo di percorso' ($none -notmatch 'data-ks-scope|data-ks-current-path')
$sec = $R::Links(5, 0, 0)
Check 'solo settore: scope del settore e settore corrente' ($sec.Contains("data-ks-scope-sector='5'") -and $sec -notmatch 'data-ks-scope-category' -and (Count $sec "aria-current='location'") -eq 1 -and $sec -match "data-ks-current-path='current' aria-current='location' href='articoli.aspx\?st=5'")
$cat = $R::Links(5, 51, 0)
Check 'categoria: scope settore e categoria, settore non corrente' ($cat.Contains("data-ks-scope-sector='5' data-ks-scope-category='51'") -and $cat -notmatch 'aria-current' -and $cat -notmatch 'data-ks-scope-tipology')
$tip = $R::Links(5, 51, 511)
Check 'tipologia: scope completo' ($tip.Contains("data-ks-scope-sector='5' data-ks-scope-category='51' data-ks-scope-tipology='511'"))
# tree
$t = $R::TreeHtml()
Check 'albero: marcatore e un elemento per settore' ($t.StartsWith('<ul class="sub-nav-menu ks-mobile-catalog-list" data-ks-mobile-tree="1">') -and (Count $t 'class="nav-mb-item ks-mobile-sector-item"') -eq 2)
Check 'albero: settore con figli = pulsante e pannello' ($t.Contains("<button type=""button"" data-ks-path='s:5:0:branch' class=""sub-nav-link collapsed"" data-bs-toggle=""collapse"" data-bs-target='#ks-mobile-sector-5' aria-expanded=""false"" aria-controls='ks-mobile-sector-5'>") -and $t.Contains("<div id='ks-mobile-sector-5' class=""collapse"">"))
Check 'albero: settore senza figli = link diretto' ($t -match "<a class=""sub-nav-link ks-mobile-direct-link"" data-ks-path='s:7:0:leaf' href='articoli.aspx\?st=7'>")
Check 'albero: Tutto in settore e categoria' ($t.Contains("data-ks-path='s:5:0:all' href='articoli.aspx?st=5'>Tutto in Casa &amp; Ufficio</a>") -and $t.Contains("data-ks-path='c:51:5:all'"))
Check 'albero: categoria con figli = pulsante, senza figli = link' ($t.Contains("data-ks-path='c:51:5:branch'") -and $t.Contains("<div id='ks-mobile-category-51' class=""collapse""><ul class=""sub-nav-menu sub-menu-level-2"">") -and $t -match "ks-mobile-direct-link"" data-ks-path='c:52:5:leaf'")
Check 'albero: tipologie con padre e nome codificato' ($t.Contains("data-ks-path='t:511:51:leaf'") -and $t.Contains('USB &lt;C&gt;') -and $t.Contains("data-ks-path='t:512:51:leaf'"))
Check 'albero: nessun percorso dal server' ($t -notmatch 'data-ks-current-path|aria-current')
Check 'albero: id univoci' ((@([regex]::Matches($t, " id='([^']+)'") | ForEach-Object { $_.Groups[1].Value }) | Group-Object | Where-Object { $_.Count -gt 1 }).Count -eq 0)
# versions
$v = ([string]$R::Versions()).Split('|')
Check 'versione del telefono diversa da quella del computer e stabile' ($v[0] -ne $v[1] -and $v[0] -eq $v[2] -and $v[0] -match '^[0-9a-f]{16}$')
Check 'versione del telefono cambia se cambia solo l''albero' ($R::VersionAfterRename() -ne $v[0])
# path rule (same as before)
Check 'regola: settore branch col solo settore = ancestor' ($R::State(5, 0, 0, 's', 'branch') -eq 'ancestor')
Check 'regola: settore all col solo settore = current' ($R::State(5, 0, 0, 's', 'all') -eq 'current')
Check 'regola: settore all con categoria = nulla' ($R::State(5, 51, 0, 's', 'all') -eq '')
Check 'regola: categoria all a fine percorso = current' ($R::State(5, 51, 0, 'c', 'all') -eq 'current')
Check 'regola: categoria branch con tipologia = ancestor' ($R::State(5, 51, 511, 'c', 'branch') -eq 'ancestor')
Check 'regola: tipologia leaf = current' ($R::State(5, 51, 511, 't', 'leaf') -eq 'current')
Check 'regola: altro settore = nulla' ($R::State(7, 0, 0, 's', 'leaf') -eq '')
# handler, header, script
$h = Read-Src 'App_Code/CatalogMenuFragmentHandler.vb'
Check 'handler: m solo uguale a 1, altrimenti 404' ($h.Contains('QueryString.GetValues("m")') -and $h -match 'modes\.Length <> 1 OrElse Not String\.Equals\(modes\(0\), "1", StringComparison\.Ordinal\)' -and $h -match 'StatusCode = 404')
Check 'handler: m=1 usa l''albero del telefono' ($h.Contains('If(mobile, CatalogMegaMenuRenderer.GetMobileTree(sectors), CatalogMegaMenuRenderer.GetPanels(sectors))'))
$ascx = Read-Src 'Public/ui/controls/SiteHeader.ascx'; $hvb = Read-Src 'Public/ui/controls/SiteHeader.ascx.vb'
Check 'header: niente piu Repeater del telefono' ($ascx -notmatch 'rptNav\w*Mobile' -and $ascx.Contains('<div id="ks-mobile-catalog-root" class="collapse show"><asp:Literal ID="litMobileCatalog" runat="server" EnableViewState="false" /></div>'))
Check 'header: elenco dei settori con versione del telefono' ($hvb.Contains('"?m=1&v=" & CatalogMegaMenuRenderer.GetMobileTree(sectors).Version') -and $hvb.Contains('CatalogMegaMenuRenderer.RenderMobileSectorLinks(sectors, _headerCurrentScope, src)'))
$js = Read-Src 'Public/assets/keepstore/js/ks-page-flags.js'
$bind = $js.Substring($js.IndexOf('  function bindMobileCatalogPanels() {'), 900)
Check 'script: i pannelli si legano solo dopo l''arrivo dell''albero' ($bind -match "var lazyList = root && q\(root, ':scope > ul\[data-ks-menu-src\]'\);\s+if \(lazyList && root\.getAttribute\('data-ks-menu-loaded'\) !== '1'\) return;")
$load = $js.Substring($js.IndexOf('  function bindMobileMenuLoader() {'), $js.IndexOf('  function bindMobileCatalogPanels() {') - $js.IndexOf('  function bindMobileMenuLoader() {'))
Check 'script: albero accettato solo se valido' ($load.Contains("var tree = tpl.content.firstElementChild;") -and $load.Contains("tree.nextElementSibling || !tree.matches('ul.ks-mobile-catalog-list[data-ks-mobile-tree]')") -and $load.Contains("!q(tree, ':scope > li.ks-mobile-sector-item')) { state = 0; return; }"))
Check 'script: a cassetto aperto col fuoco o un dito sull''elenco non si sostituisce' ($load.Contains("drawer.classList.contains('show') && (touching || root.contains(document.activeElement))) return;"))
Check 'script: segna il percorso, poi sostituisce, poi lega' ($load -match 'markPath\(tree\);\s+list\.parentNode\.replaceChild\(tree, list\);\s+root\.setAttribute\(''data-ks-menu-loaded'', ''1''\);\s+state = 3;\s+bindMobileCatalogPanels\(\);')
Check 'script: errore = si riprova' ($load.Contains('} catch (err) { state = 0; }') -and $load.Contains('}, function () { state = 0; });'))
Check 'script: in quiete solo pronto, nella pagina all''apertura' ($load -match 'ready = tree;\s+state = 2;\s+if \(opened\) apply\(\);' -and $load.Contains('if (state === 2) apply(); else load();'))
Check 'script: chiesto all''apertura del cassetto e in quiete sotto 1200' ($load.Contains("drawer.addEventListener('show.bs.offcanvas', function () {") -and $load.Contains("window.matchMedia('(max-width: 1199px)')"))
Check 'script: avviato da boot e dal timer' (([regex]::Matches($js, 'bindMobileMenuLoader\(\);')).Count -ge 2)
"$n controlli, $fail falliti"
if ($fail) { exit 1 }
