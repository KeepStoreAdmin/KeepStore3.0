<%@ Page Title="Catalogo" Language="VB" MasterPageFile="~/Page.master" AutoEventWireup="false" CodeFile="articoli.aspx.vb" Inherits="Articoli" %>
<%@ Reference Control="~/Public/ui/controls/ProductCard.ascx" %>

<%@ Register Src="~/Public/ui/controls/Breadcrumb.ascx" TagPrefix="ks" TagName="Breadcrumb" %>

<asp:Content ID="TitleContent1" ContentPlaceHolderID="TitleContent" runat="server">
    <asp:Literal ID="litCatalogTitle" runat="server" Mode="Encode" EnableViewState="false" />
</asp:Content>

<asp:Content ID="HeadContent1" ContentPlaceHolderID="HeadContent" runat="server">
    <asp:Literal ID="litSeoHead" runat="server" EnableViewState="false" />
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/catalog-ui.css") %>?v=20261224-catalog-filters-layout-1a" />
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/catalog-filters-ui.css") %>?v=20261224-filters-panel-counts-1a" />
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/catalog-product-flow.css") %>?v=20261207-catalog-qty-touch-1b" />
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/catalog-compact.css") %>?v=20261224-card-density-1a" />
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/ks-catalog-unavailable.css") %>?v=20261205-catalog-unavailable-1a" />
    <style>
        #ksCatalogPage .ks-catalog-guide-link { display: inline-flex; align-items: center; justify-content: center; min-width: 44px; min-height: 44px; padding: 10px 14px; max-width: 100%; white-space: normal; text-align: center; }
        #ksCatalogPage .ks-catalog-guide-link:focus-visible { outline: 3px solid currentColor; outline-offset: 3px; transition: none; }
    </style>
    <noscript><style>@media (max-width: 1199.98px) { html body #ksCatalogPage #ksCatalogResults .ks-catalog-guide-link { display: inline-flex !important; order: 4; } }</style></noscript>
</asp:Content>

<asp:Content ID="BreadcrumbContent1" ContentPlaceHolderID="BreadcrumbContent" runat="server">
    <ks:Breadcrumb ID="Breadcrumb1" runat="server" />
</asp:Content>

<asp:Content ID="MainContent1" ContentPlaceHolderID="MainContent" runat="server">
    <asp:HiddenField ID="hfCartMutationRequestId" runat="server" />

    <asp:Panel ID="ksPageTitle" runat="server" CssClass="py-3 ks-catalog-titlebar">
        <div class="container">
            <div class="d-flex flex-column flex-sm-row align-items-start align-items-sm-end justify-content-between gap-3">
                <div class="d-flex flex-column gap-2">
                    <h1 class="title h4 mb-0 text-break ks-catalog-heading"><asp:Literal ID="litCatalogHeading" runat="server" Mode="Encode" EnableViewState="false" /></h1>
                    <div class="d-none">
                        <asp:Label ID="lblRicerca" runat="server" Visible="false" Text="Risultati ricerca:" />
                        <asp:Label ID="lblRisultati" runat="server" />
                        <asp:Label ID="lblTrovati" runat="server" />
                    </div>
                </div>
            </div>
        </div>
    </asp:Panel>

    <section id="ksCatalogPage"
             class="flat-content ks-catalog-page"
             data-ks-async-cart-endpoint="<%= ResolveUrl("~/catalog_cart_async.aspx") %>"
             data-ks-async-cart-token="<%= System.Web.HttpUtility.HtmlAttributeEncode(CatalogAsyncCartToken) %>">
        <div id="ksCatalogCartStatus" class="visually-hidden" role="status" aria-live="polite" aria-atomic="true"></div>
        <div class="container">
            <div class="tf-product-view-content wrapper-control-shop">

                <div id="ksCatalogFiltersPanel" class="canvas-filter-product sidebar-filter handle-canvas left" aria-label="Filtri catalogo" tabindex="-1">
                    <div class="canvas-wrapper">
                        <div class="canvas-header d-flex d-xl-none">
                            <h5 class="title">Filtri</h5>
                            <button type="button" class="icon-close link icon-close-popup close-filter" aria-label="Chiudi filtri"></button>
                        </div>

                        <div class="canvas-body">
                            <asp:Panel ID="pnlCatalogCategoryNav" runat="server" CssClass="facet-categories ks-catalog-category-nav" Visible="false">
                                <asp:Literal ID="litCatalogCategoryNav" runat="server" EnableViewState="false" />
                            </asp:Panel>

                            <asp:Panel ID="pnlCatalogPriceFilter" runat="server" CssClass="widget-facet facet-price ks-facet-box" DefaultButton="btnCatalogPriceApply">
                                <details class="ks-facet-details" open>
                                <summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">Prezzo</span></summary>
                                <div class="box-price-product">
                                    <div class="form-filter-price">
                                        <div class="cols w-100">
                                            <fieldset class="box-price-item">
                                                <asp:Label runat="server" AssociatedControlID="txtCatalogPriceMin" Text="Prezzo minimo" />
                                                <asp:TextBox ID="txtCatalogPriceMin" runat="server" ClientIDMode="Static" CssClass="ks-catalog-price-min price-input" MaxLength="64" inputmode="decimal" aria-describedby="ksCatalogPriceHint" />
                                            </fieldset>
                                            <span class="br-line" aria-hidden="true"></span>
                                            <fieldset class="box-price-item">
                                                <asp:Label runat="server" AssociatedControlID="txtCatalogPriceMax" Text="Prezzo massimo" />
                                                <asp:TextBox ID="txtCatalogPriceMax" runat="server" ClientIDMode="Static" CssClass="ks-catalog-price-max price-input" MaxLength="64" inputmode="decimal" aria-describedby="ksCatalogPriceHint" />
                                            </fieldset>
                                        </div>
                                        <asp:Button ID="btnCatalogPriceApply" runat="server" Text="Applica" CssClass="ks-catalog-price-apply" CausesValidation="false" OnClick="btnCatalogPriceApply_Click" />
                                    </div>
                                </div>
                                <p id="ksCatalogPriceHint" class="ks-price-filter-hint">Puoi lasciare vuoto uno dei due limiti.</p>
                                <asp:Panel ID="ksCatalogPriceError" runat="server" ClientIDMode="Static" CssClass="ks-price-filter-error" Visible="false" role="alert" tabindex="-1">
                                    <asp:Literal ID="litCatalogPriceError" runat="server" Mode="Encode" />
                                </asp:Panel>
                                </details>
                            </asp:Panel>

                            <%-- CATALOG-FILTERS-LAYOUT-1A: una sola sezione per le scelte si/no (prima Disponibilita dentro ksFilters, Offerte e Condizione a parte). --%>
                            <details class="widget-facet facet-fieldset ks-facet-availability ks-facet-box ks-facet-details" open>
                                <summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">Disponibilità e offerte</span></summary>
                                <div class="box-fieldset-item">
                                    <fieldset class="fieldset-item ks-filter-checkbox">
                                        <asp:CheckBox ID="CheckBox_Disponibile" runat="server" Text="Solo disponibili" data-ks-batch-key="disponibile" data-ks-batch-value="1" AutoPostBack="true" />
                                    </fieldset>
                                    <div class="fieldset-item">
                                        <a ID="lnkCatalogDeals" runat="server" class="ks-filter-option link">
                                            <span>Solo offerte</span>
                                            <small ID="catalogDealsState" runat="server" Visible="false">Attivo</small>
                                        </a>
                                    </div>
                                    <div class="fieldset-item">
                                        <a ID="lnkCatalogRefurbished" runat="server" class="ks-filter-option link">
                                            <span>Solo ricondizionati</span>
                                            <small ID="catalogRefurbishedState" runat="server" Visible="false">Attivo</small>
                                        </a>
                                    </div>
                                </div>
                            </details>

                            <%-- SITE-PERF-2C1: i modelli dei quattro elenchi dei filtri restano senza rientro e senza ViewState (circa 270 KB per pagina); vedi Tools/Test-SitePerf2C.ps1 --%>
                            <asp:Panel ID="ksFilters" runat="server">
                                <details id="facetMarche" runat="server" class="widget-facet facet-fieldset ks-brand-facet ks-facet-box ks-facet-details ks-facet-list" data-ks-facet="mr">
                                    <summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">Marca</span><asp:Literal ID="litFacetStateMr" runat="server" EnableViewState="false" /></summary>
                                    <div class="box-fieldset-item">
                                        <asp:DataList ID="DataList2" runat="server" DataSourceID="sdsMarche" RepeatLayout="Flow" CssClass="ks-filter-list" EnableViewState="false">
                                            <ItemTemplate>
<fieldset class="fieldset-item">
<a class='ks-filter-option link<%# If(ThemeManager.CatalogFilterSelected("mr", Container.DataItem), " active", FacetParentCss("mr", Container.DataItem)) %>'<%# If(ThemeManager.CatalogFilterSelected("mr", Container.DataItem), " aria-current=""true""", "") %> href='<%# ThemeManager.CatalogFilterUrl("mr", Container.DataItem) %>' data-ks-batch-key="mr" data-ks-batch-value='<%# ThemeManager.CatalogFilterId("mr", Container.DataItem) %>'>
<span><%# Server.HtmlEncode(Convert.ToString(Eval("descrizione"))) %><%# FacetContextHtml(Container.DataItem) %></span><%# FacetParentNote("mr", Container.DataItem) %>
<small><%# If(UiData.HasColumn(Container.DataItem, "Numero"), Eval("Numero"), "") %></small>
</a>
</fieldset>
</ItemTemplate>
                                        </asp:DataList>
                                    </div>
                                </details>

                                <details id="facetTipologie" runat="server" class="widget-facet facet-fieldset ks-facet-box ks-facet-details ks-facet-list" data-ks-facet="tp">
                                    <summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">Tipo di prodotto</span><asp:Literal ID="litFacetStateTp" runat="server" EnableViewState="false" /></summary>
                                    <div class="box-fieldset-item">
                                        <asp:DataList ID="DataList3" runat="server" DataSourceID="sdsTipologie" RepeatLayout="Flow" CssClass="ks-filter-list" EnableViewState="false">
                                            <ItemTemplate>
<fieldset class="fieldset-item">
<a class='ks-filter-option link<%# If(ThemeManager.CatalogFilterSelected("tp", Container.DataItem), " active", FacetParentCss("tp", Container.DataItem)) %>'<%# If(ThemeManager.CatalogFilterSelected("tp", Container.DataItem), " aria-current=""true""", "") %> href='<%# ThemeManager.CatalogFilterUrl("tp", Container.DataItem) %>' data-ks-batch-key="tp" data-ks-batch-value='<%# ThemeManager.CatalogFilterId("tp", Container.DataItem) %>'>
<span><%# Server.HtmlEncode(Convert.ToString(Eval("descrizione"))) %><%# FacetContextHtml(Container.DataItem) %></span><%# FacetParentNote("tp", Container.DataItem) %>
<small><%# If(UiData.HasColumn(Container.DataItem, "Numero"), Eval("Numero"), "") %></small>
</a>
</fieldset>
</ItemTemplate>
                                        </asp:DataList>
                                    </div>
                                </details>

                                <details id="facetGruppi" runat="server" class="widget-facet facet-fieldset ks-facet-box ks-facet-details ks-facet-list" data-ks-facet="gr">
                                    <summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">Caratteristiche</span><asp:Literal ID="litFacetStateGr" runat="server" EnableViewState="false" /></summary>
                                    <div class="box-fieldset-item">
                                        <asp:DataList ID="DataList1" runat="server" DataSourceID="sdsGruppo" RepeatLayout="Flow" CssClass="ks-filter-list" EnableViewState="false">
                                            <ItemTemplate>
<fieldset class="fieldset-item">
<a class='ks-filter-option link<%# If(ThemeManager.CatalogFilterSelected("gr", Container.DataItem), " active", FacetParentCss("gr", Container.DataItem)) %>'<%# If(ThemeManager.CatalogFilterSelected("gr", Container.DataItem), " aria-current=""true""", "") %> href='<%# ThemeManager.CatalogFilterUrl("gr", Container.DataItem) %>' data-ks-batch-key="gr" data-ks-batch-value='<%# ThemeManager.CatalogFilterId("gr", Container.DataItem) %>'>
<span><%# Server.HtmlEncode(Convert.ToString(Eval("descrizione"))) %><%# FacetContextHtml(Container.DataItem) %></span><%# FacetParentNote("gr", Container.DataItem) %>
<small><%# If(UiData.HasColumn(Container.DataItem, "Numero"), Eval("Numero"), "") %></small>
</a>
</fieldset>
</ItemTemplate>
                                        </asp:DataList>
                                    </div>
                                </details>

                                <details id="facetSottogruppi" runat="server" class="widget-facet facet-fieldset ks-facet-box ks-facet-details ks-facet-list" data-ks-facet="sg">
                                    <summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">Altre caratteristiche</span><asp:Literal ID="litFacetStateSg" runat="server" EnableViewState="false" /></summary>
                                    <div class="box-fieldset-item">
                                        <asp:DataList ID="DataList4" runat="server" DataSourceID="sdsSottogruppo" RepeatLayout="Flow" CssClass="ks-filter-list" EnableViewState="false">
                                            <ItemTemplate>
<fieldset class="fieldset-item">
<a class='ks-filter-option link<%# If(ThemeManager.CatalogFilterSelected("sg", Container.DataItem), " active", FacetParentCss("sg", Container.DataItem)) %>'<%# If(ThemeManager.CatalogFilterSelected("sg", Container.DataItem), " aria-current=""true""", "") %> href='<%# ThemeManager.CatalogFilterUrl("sg", Container.DataItem) %>' data-ks-batch-key="sg" data-ks-batch-value='<%# ThemeManager.CatalogFilterId("sg", Container.DataItem) %>'>
<span><%# Server.HtmlEncode(Convert.ToString(Eval("descrizione"))) %><%# FacetContextHtml(Container.DataItem) %></span><%# FacetParentNote("sg", Container.DataItem) %>
<small><%# If(UiData.HasColumn(Container.DataItem, "Numero"), Eval("Numero"), "") %></small>
</a>
</fieldset>
</ItemTemplate>
                                        </asp:DataList>
                                    </div>
                                </details>

                                <asp:Panel ID="filtritagliaecolore" runat="server" Visible="false" CssClass="widget-facet facet-fieldset ks-facet-box">
                                    <details class="ks-facet-details" open>
                                    <summary class="ks-facet-summary"><span class="facet-title title-sidebar fw-semibold">Varianti</span></summary>
                                    <div class="box-fieldset-item">
                                        <fieldset class="fieldset-item d-block">
                                            <asp:Label runat="server" AssociatedControlID="Drop_Filtra_Taglia" CssClass="body-text-3 mb-1" Text="Taglia" />
                                            <asp:DropDownList ID="Drop_Filtra_Taglia" runat="server" data-ks-batch-key="taglia" data-ks-batch-value="server-options" CssClass="form-select" AutoPostBack="true" />
                                        </fieldset>
                                        <fieldset class="fieldset-item d-block">
                                            <asp:Label runat="server" AssociatedControlID="Drop_Filtra_Colore" CssClass="body-text-3 mb-1" Text="Colore" />
                                            <asp:DropDownList ID="Drop_Filtra_Colore" runat="server" data-ks-batch-key="colore" data-ks-batch-value="server-options" CssClass="form-select" AutoPostBack="true" />
                                        </fieldset>
                                    </div>
                                    </details>
                                </asp:Panel>
                            </asp:Panel>

                            <%-- Sotto 1200 px lo script sposta qui viste, "Mostra" e Guida della barra sopra i prodotti (stessi nodi). --%>
                            <div class="ks-filter-display tf-control-view d-xl-none" data-ks-display-slot hidden>
                                <h6 class="title fw-medium">Visualizzazione</h6>
                                <p id="ksBatchDisplayHint" class="ks-filter-display-hint" data-ks-batch-display-hint hidden>Applica o annulla le selezioni prima di cambiare quanti prodotti mostrare.</p>
                            </div>
                        </div>

                        <div class="canvas-bottom d-flex d-xl-none ks-filter-footer">
                            <div data-ks-batch-actions hidden class="ks-filter-batch-actions">
                                <button type="button" class="tf-btn" data-ks-batch-apply>Applica filtri</button>
                                <button type="button" class="tf-btn" data-ks-batch-cancel>Annulla</button>
                            </div>
                            <p id="ksBatchPriceHint" data-ks-batch-price-hint hidden>Applica o annulla le selezioni prima di modificare il prezzo.</p>
                            <div id="ksBatchStatus" class="visually-hidden" role="status" aria-live="polite" aria-atomic="true"></div>
                            <a class="tf-btn btn-reset w-100" href="<%= Server.HtmlEncode(ClearCatalogFiltersUrl) %>">
                                <span class="caption text-white">Reset filtri</span>
                            </a>
                        </div>
                    </div>
                </div>

                <div class="content-area">
                    <p class="body-text-3 text-main-2 mb-2 ks-price-basis-note"><asp:Label ID="lblPrezzi" runat="server" /></p>
                    <asp:Panel ID="pnlCatalogDepartmentTiles" runat="server" Visible="false" CssClass="ks-dept-tiles">
                        <asp:Literal ID="litCatalogDepartmentTiles" runat="server" EnableViewState="false" />
                    </asp:Panel>
                    <asp:Panel ID="pnlCatalogDepartmentsMobile" runat="server" Visible="false" CssClass="ks-catalog-category-nav ks-catalog-departments-mobile d-xl-none">
                        <details class="ks-catalog-departments">
                            <summary>Esplora i reparti</summary>
                            <asp:Literal ID="litCatalogCategoryNavMobile" runat="server" EnableViewState="false" />
                        </details>
                    </asp:Panel>
                    <div id="ksCatalogResults" class="tf-shop-control flex-wrap gap-10">
                        <div class="ks-shop-control-summary d-flex flex-wrap align-items-center gap-10">
                            <button id="filterShop" type="button" class="tf-btn-filter d-flex d-xl-none" aria-controls="ksCatalogFiltersPanel" aria-expanded="false" aria-haspopup="dialog">
                                <svg class="ks-filter-icon" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true" focusable="false"><path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12"/><circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/></svg>
                                <span class="body-md-2 fw-medium">Filtri</span><asp:Literal ID="litFilterCount" runat="server" EnableViewState="false" />
                            </button>
                            <p class="ks-catalog-result-summary body-text-3 mb-0" aria-live="polite">
                                <asp:Label ID="lblLinee" runat="server" Text="" Visible="false" />
                                <asp:Label ID="lblCatalogSummary" runat="server" Text="Sfoglia il catalogo" />
                            </p>
                            <% If Not CatalogPricesReserved Then %><a class="tf-btn btn-line ks-catalog-guide-link" href="<%= Server.HtmlEncode(CatalogShoppingGuideUrl) %>">Guida agli acquisti</a><% End If %>
                        </div>

                        <div class="tf-control-view flat-title-tab-product flex-wrap">
                            <ul class="tf-control-layout menu-tab-line" role="tablist" aria-label="Visualizzazione prodotti">
                                <li role="presentation">
                                    <a href="#" class="ks-view-layout-switch active" data-ks-layout="tabgrid-1" role="tab" aria-label="Vista griglia" aria-pressed="true" aria-selected="true">
                                        <i class="icon-menu-dots" aria-hidden="true"></i>
                                    </a>
                                </li>
                                <li role="presentation">
                                    <a href="#" class="ks-view-layout-switch" data-ks-layout="tabgrid-2" role="tab" aria-label="Vista griglia compatta" aria-pressed="false" aria-selected="false">
                                        <i class="icon-dot-line" aria-hidden="true"></i>
                                    </a>
                                </li>
                                <li role="presentation">
                                    <a href="#" class="ks-view-layout-switch" data-ks-layout="tablist-1" role="tab" aria-label="Vista lista" aria-pressed="false" aria-selected="false">
                                        <i class="icon-list-1" aria-hidden="true"></i>
                                    </a>
                                </li>
                                <li role="presentation">
                                    <a href="#" class="ks-view-layout-switch" data-ks-layout="tablist-2" role="tab" aria-label="Vista lista compatta" aria-pressed="false" aria-selected="false">
                                        <i class="icon-list-2" aria-hidden="true"></i>
                                    </a>
                                </li>
                            </ul>

                            <div class="tf-control-sort type-sort-quatity tf-sort ks-toolbar-select">
                                <i class="icon-menu-dots" aria-hidden="true"></i>
                                <asp:DropDownList ID="Drop_Righe" runat="server" CssClass="ks-toolbar-native-select" AutoPostBack="true" aria-label="Numero prodotti per pagina">
                                    <asp:ListItem Value="12" Text="Mostra: 12"></asp:ListItem>
                                    <asp:ListItem Value="24" Text="Mostra: 24"></asp:ListItem>
                                    <asp:ListItem Value="48" Text="Mostra: 48"></asp:ListItem>
                                    <asp:ListItem Value="96" Text="Mostra: 96"></asp:ListItem>
                                </asp:DropDownList>
                                <i class="icon-arrow-down" aria-hidden="true"></i>
                            </div>

                            <div class="tf-control-sort type-sort-by ks-sort-control">
                                <div class="tf-sort ks-toolbar-select ks-sort-native-control">
                                    <i class="icon-sort" aria-hidden="true"></i>
                                    <span class="ks-toolbar-select-label" aria-hidden="true">Ordina:</span>
                                    <asp:DropDownList ID="Drop_Ordinamento" runat="server" CssClass="ks-toolbar-native-select" AutoPostBack="true" aria-label="Ordinamento prodotti">
                                        <asp:ListItem Value="" Text="Consigliati"></asp:ListItem>
                                        <asp:ListItem Value="P_basso" Text="Prezzo crescente"></asp:ListItem>
                                        <asp:ListItem Value="P_alto" Text="Prezzo decrescente"></asp:ListItem>
                                        <asp:ListItem Value="P_offerta" Text="Offerte"></asp:ListItem>
                                        <asp:ListItem Value="P_disponibilita" Text="Disponibilità"></asp:ListItem>
                                        <asp:ListItem Value="P_recenti" Text="Inseriti di recente"></asp:ListItem>
                                        <asp:ListItem Value="P_popolarita" Text="Più visualizzati"></asp:ListItem>
                                        <asp:ListItem Value="P_codice" Text="Codice"></asp:ListItem>
                                        <asp:ListItem Value="P_descrizione" Text="Nome"></asp:ListItem>
                                    </asp:DropDownList>
                                    <i class="icon-arrow-down" aria-hidden="true"></i>
                                </div>

                                <div class="tf-dropdown-sort tf-sort ks-sort-dropdown" data-ks-sort-dropdown>
                                    <button type="button" class="btn-select ks-sort-trigger" aria-label="Ordina prodotti. Selezione attuale: Consigliati" aria-haspopup="listbox" aria-expanded="false" aria-controls="ksCatalogSortMenu">
                                        <i class="ks-sort-trigger-icon icon-sort" aria-hidden="true"></i>
                                        <span class="ks-sort-trigger-label" aria-hidden="true">Ordina:</span>
                                        <span class="ks-sort-trigger-value">Consigliati</span>
                                        <i class="icon-arrow-down ks-sort-trigger-arrow" aria-hidden="true"></i>
                                    </button>
                                    <div id="ksCatalogSortMenu" class="dropdown-menu ks-sort-menu" role="listbox" aria-label="Criterio di ordinamento">
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="true" data-ks-sort-value="" data-ks-sort-icon="icon-sort"><i class="icon-sort" aria-hidden="true"></i><span>Consigliati</span></button>
                                        <% If Not CatalogPricesReserved Then %>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_basso" data-ks-sort-icon="icon-money-bag"><i class="icon-money-bag" aria-hidden="true"></i><span>Prezzo crescente</span></button>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_alto" data-ks-sort-icon="icon-money-bag"><i class="icon-money-bag" aria-hidden="true"></i><span>Prezzo decrescente</span></button>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_offerta" data-ks-sort-icon="icon-fire"><i class="icon-fire" aria-hidden="true"></i><span>Offerte</span></button>
                                        <% End If %>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_disponibilita" data-ks-sort-icon="icon-check"><i class="icon-check" aria-hidden="true"></i><span>Disponibilità</span></button>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_recenti" data-ks-sort-icon="icon-clock"><i class="icon-clock" aria-hidden="true"></i><span>Inseriti di recente</span></button>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_popolarita" data-ks-sort-icon="icon-star"><i class="icon-star" aria-hidden="true"></i><span>Più visualizzati</span></button>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_codice" data-ks-sort-icon="icon-sort"><i class="icon-sort" aria-hidden="true"></i><span>Codice</span></button>
                                        <button type="button" class="ks-sort-option" role="option" aria-selected="false" data-ks-sort-value="P_descrizione" data-ks-sort-icon="icon-sort"><i class="icon-sort" aria-hidden="true"></i><span>Nome</span></button>
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div id="ksActiveFilters" class="meta-filter-shop ks-active-filters" runat="server" Visible="false">
                        <div id="applied-filters">
                            <asp:Repeater ID="rptActiveFilters" runat="server">
                                <ItemTemplate>
                                    <a class="ks-applied-filter" href='<%# Server.HtmlEncode(Convert.ToString(Eval("RemoveUrl"))) %>'>
                                        <span class="caption"><%# Server.HtmlEncode(Convert.ToString(Eval("Label"))) %></span>
                                        <i class="icon icon-close" aria-hidden="true"></i>
                                    </a>
                                </ItemTemplate>
                            </asp:Repeater>
                        </div>

                        <a id="remove-all" class="remove-all-filters" href="<%= Server.HtmlEncode(ClearCatalogFiltersUrl) %>">
                            <span class="caption">Rimuovi tutto</span>
                            <i class="icon icon-close" aria-hidden="true"></i>
                        </a>
                    </div>

                    <asp:PlaceHolder ID="phProductCardPreview" runat="server" Visible="false" />

                    <div class="gridLayout-wrapper">
                        <asp:ListView ID="lvProdotti" runat="server" DataSourceID="sdsArticoli" OnPagePropertiesChanging="lvProdotti_PagePropertiesChanging" OnPreRender="lvProdotti_PreRender" OnDataBinding="lvProdotti_DataBinding" OnDataBound="lvProdotti_DataBound">
                            <LayoutTemplate>
                                <div id="gridLayout" class="tf-grid-layout lg-col-4 md-col-3 sm-col-2 flat-grid-product wrapper-shop layout-tabgrid-1">
                                    <asp:PlaceHolder ID="itemPlaceholder" runat="server" />
                                </div>
                            </LayoutTemplate>

                            <ItemTemplate>
                                <asp:PlaceHolder ID="phReplacementProductCard" runat="server" />
                                <asp:PlaceHolder ID="phInlineProductCard" runat="server" ViewStateMode="Disabled">
                                <div class='<%# CatalogCardCss(Container.DataItem) %>'>
                                    <div class="card-product-wrapper">
                                        <a href='<%# CatalogProductUrl(Container.DataItem) %>' class="product-img">
                                            <img class="lazyload img-product" alt='<%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione1"))) %>'
                                                 src='<%# StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(Container.DataItem)) %>'
                                                 data-src='<%# StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(Container.DataItem)) %>' />
                                        </a>

                                        <ul class="list-product-btn top-0 end-0">
                                            <li>
                                                <button type="submit" <%# CatalogNativeCartButtonAttributes(Container.DataItem) %>
                                                    class="box-icon add-to-cart btn-icon-action hover-tooltip tooltip-left js-ks-cart-link"
                                                    aria-label="Aggiungi al carrello"
                                                    <%# CatalogActionDataAttributes(Container.DataItem) %>>
                                                    <span class="icon icon-cart2"></span>
                                                    <span class="tooltip">Aggiungi al carrello</span>
                                                </button>
                                            </li>
                                            <li class="wishlist">
                                                <a href='<%# CatalogWishlistAddUrl(Container.DataItem) %>'
                                                    class="box-icon btn-icon-action hover-tooltip tooltip-left js-ks-wishlist-link"
                                                    aria-label="Aggiungi a wishlist"
                                                    <%# CatalogActionDataAttributes(Container.DataItem) %>>
                                                    <span class="icon icon-heart2"></span>
                                                    <span class="tooltip">Wishlist</span>
                                                </a>
                                            </li>
                                            <li>
                                                <a href="#quickView" data-bs-toggle="modal"
                                                    class="box-icon quickview btn-icon-action hover-tooltip tooltip-left js-ks-quickview"
                                                    aria-label="Vista rapida"
                                                    <%# CatalogActionDataAttributes(Container.DataItem) %>>
                                                    <span class="icon icon-view"></span>
                                                    <span class="tooltip">Vista rapida</span>
                                                </a>
                                            </li>
                                            <li>
                                                <a href="#compare" data-bs-toggle="offcanvas" data-bs-target="#compare" aria-controls="compare"
                                                    class="box-icon btn-icon-action hover-tooltip tooltip-left js-ks-compare"
                                                    aria-label="Confronta articolo"
                                                    <%# CatalogActionDataAttributes(Container.DataItem) %>>
                                                    <span class="icon icon-compare1"></span>
                                                    <span class="tooltip">Confronta</span>
                                                </a>
                                            </li>
                                        </ul>

                                        <%# CatalogPromoBadgeHtml(Container.DataItem) %>

                                        <asp:PlaceHolder ID="phRefurbBadge" runat="server"
                                            Visible='<%# UiData.Int(Container.DataItem, "Ricondizionato") = 1 %>'>
                                            <div class="ks-refurb-badge"><img src="/Public/assets/images/img/refurbished.png?v=20261203" alt="Ricondizionato" width="44" height="44" decoding="async" /></div>
                                        </asp:PlaceHolder>

                                        <asp:HiddenField ID="hfID" runat="server" ViewStateMode="Enabled" Value='<%# Eval("id") %>' />
                                        <asp:HiddenField ID="hfTCId" runat="server" ViewStateMode="Enabled" Value='<%# Eval("TCId") %>' />
                                    </div>

                                    <div class="card-product-info">
                                        <div class="box-title">
                                            <div>
                                                <p class="product-tag caption text-main-2 ks-card-category">
                                                    <%# Server.HtmlEncode(CatalogCategoryLabel(Container.DataItem)) %>
                                                </p>

                                                <a class="name-product body-md-2 fw-semibold text-secondary link ks-card-title" href='<%# CatalogProductUrl(Container.DataItem) %>'>
                                                    <%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione1"))) %>
                                                </a>
                                                <p class="caption text-main-2 ks-card-brand-code">
                                                    <%# Server.HtmlEncode(CatalogBrandCodeLabel(Container.DataItem)) %>
                                                </p>
                                            </div>

                                            <div class="price-wrap fw-medium mt-1">
                                                <%# CatalogPriceHtml(Container.DataItem) %>
                                            </div>
                                            <%# CatalogPromoDetailsHtml(Container.DataItem) %>
                                        </div>

                                        <div class="box-infor-detail">
                                            <ul class="list-infor-fearture">
                                                <li>
                                                    <p class="caption name-feature">Codice:</p>
                                                    <p class="caption property"><%# Server.HtmlEncode(UiData.Str(Container.DataItem, "Codice")) %></p>
                                                </li>
                                                <li class="ks-catalog-availability-row">
                                                    <%# CatalogAvailabilityHtml(Container.DataItem) %>
                                                </li>
                                            </ul>

                                            <asp:PlaceHolder runat="server" Visible='<%# Not CatalogPricesReserved %>'>
                                            <div class='<%# CatalogQuantityBoxCss(Container.DataItem) %>' <%# CatalogQuantityBoxAttributes(Container.DataItem) %>>
                                                <asp:CheckBox ID="CheckBox_SelezioneMultipla" runat="server" CssClass="form-check-input" />
                                                <asp:TextBox ID="tbQuantita" runat="server" CssClass='<%# CatalogQuantityInputCss(Container.DataItem) %>' Text='<%# CatalogQuantityInputValue(Container.DataItem) %>' Width="70" data-ks-existing-cart-qty='<%# CatalogQuantityInputExistingQty(Container.DataItem) %>' />
                                            </div>
                                            </asp:PlaceHolder>
                                        </div>
                                    </div>

                                    <div class="card-product-btn">
                                        <asp:PlaceHolder runat="server" Visible='<%# CatalogPricesReserved %>'>
                                        <a href='<%# CatalogLoginUrl(Container.DataItem) %>' rel="nofollow" class="tf-btn btn-line w-100 ks-card-login"><span>Accedi o registrati</span></a>
                                        </asp:PlaceHolder>
                                        <asp:PlaceHolder runat="server" Visible='<%# Not CatalogPricesReserved %>'>
                                        <button type="submit" <%# CatalogNativeCartButtonAttributes(Container.DataItem) %>
                                            class="tf-btn btn-line w-100 js-ks-cart-link"
                                            aria-label="Aggiungi al carrello"
                                            <%# CatalogActionDataAttributes(Container.DataItem) %>>
                                            <span>Aggiungi al carrello</span>
                                            <i class="icon-cart-2"></i>
                                        </button>
                                        </asp:PlaceHolder>
                                        <div class="box-btn">
                                            <a href='<%# CatalogProductUrl(Container.DataItem) %>' class="tf-btn-icon style-2 type-black" aria-label="Apri dettagli prodotto">
                                                <i class="icon-view"></i>
                                                <span class="body-text-3 fw-normal">Dettagli</span>
                                            </a>
                                        </div>
                                    </div>
                                </div>
                                </asp:PlaceHolder>
                            </ItemTemplate>

                            <EmptyDataTemplate>
                                <div class="tf-empty-state text-center py-5">
                                    <div class="heading">Non abbiamo trovato prodotti per la tua ricerca</div>
                                    <asp:PlaceHolder ID="phEmptySearchQuery" runat="server" Visible="false">
                                        <p class="text-main-2 mt-2 mb-0">Ricerca: <strong><asp:Literal ID="litEmptySearchQuery" runat="server" /></strong></p>
                                    </asp:PlaceHolder>
                                    <p class="text-main-2 mt-2 mb-0">Controlla le parole chiave, prova termini piu generici o rimuovi i filtri applicati.</p>
                                    <div class="mt-4 d-flex flex-wrap gap-2 justify-content-center">
                                        <a class="tf-btn btn-fill" href="<%= Server.HtmlEncode(ClearCatalogFiltersUrl) %>">Reset filtri</a>
                                        <a class="tf-btn btn-line" href="articoli.aspx">Vai al catalogo</a>
                                        <% If Not CatalogPricesReserved Then %><a class="tf-btn btn-line ks-catalog-guide-link" href="<%= Server.HtmlEncode(CatalogShoppingGuideUrl) %>">Aiutami a trovare il prodotto</a><% End If %>
                                    </div>
                                    <div class="mt-3 d-flex flex-wrap gap-2 justify-content-center">
                                        <asp:Literal ID="litEmptySearchLinks" runat="server" />
                                    </div>
                                </div>
                            </EmptyDataTemplate>
                        </asp:ListView>
                    </div>

                    <asp:Panel ID="ksMultiFooter" runat="server" ClientIDMode="Static" CssClass="mt-4 ks-multi-footer" Visible="false">
                        <div class="ks-multi-footer__content">
                            <div>
                                <asp:PlaceHolder ID="phMultiFooterIntro" runat="server">
                                <p class="ks-multi-footer__title">
                                    <span class="ks-multi-select-icon" aria-hidden="true"></span>
                                    Acquisto multiplo
                                </p>
                                <p class="ks-multi-footer__text">Spunta la casella Seleziona sui prodotti desiderati, imposta le quantita e aggiungili insieme al carrello.</p>
                                <ul class="ks-multi-footer__steps" aria-label="Come funziona l'acquisto multiplo">
                                    <li><span>1</span>Spunta Seleziona</li>
                                    <li><span>2</span>Modifica le quantita</li>
                                    <li><span>3</span>Premi il pulsante</li>
                                </ul>
                                </asp:PlaceHolder>
                                <asp:Label ID="lblMultiSelectFeedback" runat="server" CssClass="ks-multi-footer__feedback" Visible="false" EnableViewState="false" />
                            </div>
                            <asp:Button ID="btnAggiungiSelezionati" runat="server"
                                CssClass="tf-btn btn-fill ks-multi-footer__cta"
                                CausesValidation="false"
                                UseSubmitBehavior="true"
                                Text="Aggiungi selezionati al carrello"
                                OnClick="Selezione_Multipla_Button_Click" />
                        </div>
                    </asp:Panel>

                    <asp:Panel ID="ksPagerWrap" runat="server" ClientIDMode="Static" CssClass="ks-catalog-pager-wrap" Visible="false">
                        <span class="ks-catalog-pager__engine" aria-hidden="true">
                            <asp:DataPager ID="dpProdotti" runat="server" PagedControlID="lvProdotti" PageSize="12" EnableViewState="false" />
                        </span>
                        <asp:Literal ID="litCatalogPager" runat="server" EnableViewState="false" />
                    </asp:Panel>

                    <section id="ksRecentlyViewedBlock"
                             class="ks-recently-viewed-block d-none"
                             data-ks-limit="8"
                             data-ks-server-fallback="1"
                             data-ks-placeholder="<%= ThemeManager.PlaceholderProductImageUrl() %>">
                        <div class="flat-title mb-3">
                            <h5 class="fw-semibold">Visti di recente</h5>
                            <div class="box-btn-slide relative">
                                <div class="swiper-button-prev nav-swiper nav-prev-products ks-rv-prev">
                                    <i class="icon-arrow-left-lg"></i>
                                </div>
                                <div class="swiper-button-next nav-swiper nav-next-products ks-rv-next">
                                    <i class="icon-arrow-right-lg"></i>
                                </div>
                            </div>
                        </div>
                        <div class="swiper tf-sw-products ks-recently-viewed-swiper">
                            <div class="swiper-wrapper" data-ks-recent-items>
                                <asp:Repeater ID="rptCatalogRecentlyViewed" runat="server" EnableViewState="false">
                                    <ItemTemplate>
                                        <div class="swiper-slide">
                                            <article class="card-product ks-catalog-card ks-recent-card">
                                                <div class="card-product-wrapper">
                                                    <a href='<%# CatalogProductUrl(Container.DataItem) %>' class="product-img">
                                                        <img class="lazyload img-product" alt='<%# Server.HtmlEncode(UiData.Str(Container.DataItem, "Descrizione1")) %>'
                                                             src='<%# StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(Container.DataItem)) %>'
                                                             data-src='<%# StorefrontCardImage.CardUrl(StorefrontProductImageSlots.CoverUrl(Container.DataItem)) %>' />
                                                    </a>
                                                    <ul class="list-product-btn top-0 end-0">
                                                        <li>
                                                            <asp:PlaceHolder runat="server" Visible='<%# CatalogBuyLinks(Container.DataItem) %>'>
                                                            <a href='<%# CatalogBuyLinkUrl(Container.DataItem) %>' class="box-icon btn-icon-action hover-tooltip tooltip-left ks-card-choose-variant" aria-label='<%# CatalogBuyLinkText & ": " & Server.HtmlEncode(UiData.Str(Container.DataItem, "Descrizione1")) %>'>
                                                                <span class="icon icon-cart2"></span><span class="tooltip"><%# CatalogBuyLinkText %></span>
                                                            </a>
                                                            </asp:PlaceHolder>
                                                            <asp:PlaceHolder runat="server" Visible='<%# Not CatalogBuyLinks(Container.DataItem) %>'>
                                                            <button type="submit" <%# CatalogNativeCartButtonAttributes(Container.DataItem) %>
                                                                class='<%# CatalogBuyButtonClass(Container.DataItem, "box-icon add-to-cart btn-icon-action hover-tooltip tooltip-left js-ks-cart-link") %>'
                                                                aria-label='<%# CatalogBuyButtonLabel(Container.DataItem, "Aggiungi al carrello") %>' <%# RecentCatalogActionDataAttributes(Container.DataItem) %>>
                                                                <span class="icon icon-cart2"></span><span class="tooltip"><%# CatalogBuyButtonLabel(Container.DataItem, "Aggiungi al carrello") %></span>
                                                            </button>
                                                            </asp:PlaceHolder>
                                                        </li>
                                                        <li class="wishlist">
                                                            <a href='<%# CatalogWishlistAddUrl(Container.DataItem) %>' class="box-icon btn-icon-action hover-tooltip tooltip-left js-ks-wishlist-link"
                                                               aria-label="Aggiungi a wishlist" <%# RecentCatalogActionDataAttributes(Container.DataItem) %>>
                                                                <span class="icon icon-heart2"></span><span class="tooltip">Wishlist</span>
                                                            </a>
                                                        </li>
                                                    </ul>
                                                    <%# RecentCatalogPromoBadgeHtml(Container.DataItem) %>
                                                </div>
                                                <div class="card-product-info">
                                                    <p class="product-tag caption text-main-2 ks-card-category"><%# Server.HtmlEncode(CatalogCategoryLabel(Container.DataItem)) %></p>
                                                    <a class="name-product body-md-2 fw-semibold text-secondary link ks-card-title" href='<%# CatalogProductUrl(Container.DataItem) %>'><%# Server.HtmlEncode(UiData.Str(Container.DataItem, "Descrizione1")) %></a>
                                                    <p class="caption text-main-2 ks-card-brand-code"><%# Server.HtmlEncode(CatalogBrandCodeLabel(Container.DataItem)) %></p>
                                                    <div class="price-wrap fw-medium mt-1"><%# RecentCatalogPriceHtml(Container.DataItem) %></div>
                                                    <%# RecentCatalogPromoDetailsHtml(Container.DataItem) %>
                                                    <%# CatalogAvailabilityHtml(Container.DataItem) %>
                                                    <asp:PlaceHolder runat="server" Visible='<%# CatalogBuyLinks(Container.DataItem) %>'>
                                                    <a href='<%# CatalogBuyLinkUrl(Container.DataItem) %>' class="tf-btn text-white w-100 d-lg-none ks-mobile-card-buy-cta ks-home-buy-cta ks-card-choose-variant" aria-label='<%# CatalogBuyLinkText & ": " & Server.HtmlEncode(UiData.Str(Container.DataItem, "Descrizione1")) %>'>
                                                        <span class="ks-home-buy-cta__text"><%# CatalogBuyLinkText %></span>
                                                    </a>
                                                    </asp:PlaceHolder>
                                                    <asp:PlaceHolder runat="server" Visible='<%# Not CatalogBuyLinks(Container.DataItem) %>'>
                                                    <button type="submit" <%# CatalogNativeCartButtonAttributes(Container.DataItem) %>
                                                        class='<%# CatalogBuyButtonClass(Container.DataItem, "tf-btn text-white w-100 d-lg-none ks-mobile-card-buy-cta ks-home-buy-cta js-ks-cart-link") %>'
                                                        aria-label='<%# CatalogBuyButtonLabel(Container.DataItem, "Acquista: aggiungi al carrello") %>' <%# RecentCatalogActionDataAttributes(Container.DataItem) %>>
                                                        <span class="ks-card-buy-cta__icon icon-cart-2" aria-hidden="true"></span><span class="ks-home-buy-cta__text"><%# CatalogBuyButtonLabel(Container.DataItem, "Acquista") %></span>
                                                    </button>
                                                    </asp:PlaceHolder>
                                                </div>
                                            </article>
                                        </div>
                                    </ItemTemplate>
                                </asp:Repeater>
                            </div>
                        </div>
                    </section>

                    <asp:Panel ID="tNavig" runat="server" Visible="false" />
                </div>
            </div>
        </div>
    </section>

    <div class="overlay-filter" id="overlay-filter"></div>

    <asp:SqlDataSource ID="sdsArticoli" runat="server"
        ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
        ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
        SelectCommand="SELECT 0 as id, 0 as TCId, '' as Descrizione1, '' as img1, 0 as Prezzo, 0 as PrezzoIvato, 0 as InOfferta, 0 as PrezzoPromo, 0 as PrezzoPromoIvato WHERE 1=0" />

    <asp:SqlDataSource ID="sdsMarche" runat="server"
        ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
        ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
        SelectCommand="SELECT 0 as id, '' as descrizione, '' as url WHERE 1=0" />

    <asp:SqlDataSource ID="sdsTipologie" runat="server"
        ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
        ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
        SelectCommand="SELECT 0 as id, '' as descrizione, '' as url WHERE 1=0" />

    <asp:SqlDataSource ID="sdsGruppo" runat="server"
        ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
        ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
        SelectCommand="SELECT 0 as id, '' as descrizione, '' as url WHERE 1=0" />

    <asp:SqlDataSource ID="sdsSottogruppo" runat="server"
        ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
        ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
        SelectCommand="SELECT 0 as id, '' as descrizione, '' as url WHERE 1=0" />

</asp:Content>

<asp:Content ID="ScriptsContent1" ContentPlaceHolderID="ScriptsContent" runat="server">
    <script src="<%= ThemeManager.Asset("js/catalog-ui.js") %>?v=20261224-filters-panel-counts-1a"></script>
    <script src="<%= ThemeManager.Asset("js/catalog-product-flow.js") %>?v=20261225-qty-comma-1a"></script>
    <script src="<%= ThemeManager.Asset("js/catalog-live.js") %>?v=20261225-catalog-load-guard-1a"></script>
    <script src="<%= ThemeManager.Asset("js/keepstore-product.js") %>?v=20261225-hidden-prices-1a"></script>
    <script src="<%= ThemeManager.Asset("js/keepstore-recently-viewed.js") %>?v=20261206-carousel-keys1a"></script>
</asp:Content>
