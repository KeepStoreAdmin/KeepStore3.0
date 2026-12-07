<%@ Control Language="VB" AutoEventWireup="false" CodeFile="SiteHeader.ascx.vb" Inherits="SiteHeader" %>
<header class="tf-header style-2 ks-header-ui" data-ks-header>
    <div class="tf-topbar line-bt d-none d-xl-block">
        <div class="container">
            <div class="row">
                <div class="col-xl-6 col-12">
                    <div class="topbar-left justify-content-xl-start h-100">
                        <p class="body-small text-main-2">
                            <i class="icon-headphone"></i>
                            <span>Chiamaci gratis:</span>
                            <asp:HyperLink ID="hlSupportPhoneTop" runat="server" NavigateUrl="" CssClass="text-primary link-secondary fw-semibold">
                                <asp:Literal ID="litSupportPhoneTop" runat="server" />
                            </asp:HyperLink>
                        </p>
                        <asp:PlaceHolder ID="phFreeShippingTop" runat="server" Visible="false">
                            <p class="body-small text-main-2">
                                <asp:Literal ID="litFreeShippingTop" runat="server" />
                            </p>
                        </asp:PlaceHolder>
                    </div>
                </div>
                <div class="col-xl-6 d-none d-xl-block">
                    <div class="tf-cur justify-content-end bar-lang">
                        <div class="tf-cur-item tf-currencies gap-0">
                            <i class="icon icon-budget"></i>
                            <div class="tf-curs">
                                <select class="image-select center style-default type-cur" aria-label="Valuta" disabled="disabled">
                                    <option selected>EUR</option>
                                </select>
                            </div>
                        </div>
                        <div class="tf-cur-item tf-languages gap-0">
                            <i class="icon icon-global"></i>
                            <div class="tf-lans">
                                <select class="image-select center style-default type-lan" aria-label="Lingua" id="ksLanguageSelect" data-ks-language>
                                    <option value="it" selected>Italiano</option>
                                </select>
                            </div>
                        </div>
                        <a id="lnkAccount" runat="server" href="/login.aspx" class="tf-cur-item link">
                            <i class="icon-user-3"></i>
                            <span class="body-small">
                                <asp:MultiView ID="mvLogin" runat="server">
                                    <asp:View ID="vwLoginOff" runat="server">
                                        <span id="lblLogin" runat="server">La tua Dashboard</span>
                                    </asp:View>
                                    <asp:View ID="vwLoginOn" runat="server">
                                        <span><span>Ciao</span>, <asp:Label ID="lblUtente" runat="server" /></span>
                                        <span class="d-none"><asp:Label ID="lblAccesso" runat="server" /></span>
                                    </asp:View>
                                </asp:MultiView>
                            </span>
                            <i class="icon-arrow-down"></i>
                        </a>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <div class="inner-header">
        <div class="container">
            <div class="row align-items-center g-3">
                <div class="col-md-3 col-7 d-flex align-items-center">
                    <div class="logo-site">
                        <a href="Default.aspx">
                            <asp:Image ID="imgLogo" runat="server" AlternateText="KeepStore" CssClass="d-none d-md-inline-block" ImageUrl="" />
                            <asp:Image ID="imgLogoMobile" runat="server" AlternateText="KeepStore" CssClass="d-inline-block d-md-none" ImageUrl="" />
                        </a>
                    </div>
                </div>
                <div class="col-md-6 d-none d-md-block">
                    <div class="header-center">
                        <div class="form-search-product m-auto ks-search-shell" data-ks-search-form="desktop">
                            <div class="select-category">
                                <asp:Label runat="server" AssociatedControlID="product_cat" CssClass="visually-hidden" Text="Ambito di ricerca" />
                                <asp:DropDownList ID="product_cat" runat="server" ClientIDMode="AutoID" EnableViewState="false" CssClass="dropdown_product_cat ks-search-category-select" />
                            </div>
                            <span class="br-line type-vertical bg-line"></span>
                            <fieldset>
                                <asp:TextBox ID="tbCerca" runat="server" ClientIDMode="Static" placeholder="Cerca prodotti, codici o EAN/GTIN" AutoCompleteType="Disabled" />
                            </fieldset>
                            <button id="btnSearch" runat="server" ClientIDMode="Static" type="submit" class="btn-submit-form" aria-label="Cerca">
                                <i class="icon-search"></i>
                            </button>
                            <div class="ks-search-suggest" id="ksSearchSuggestDesktop" aria-live="polite"></div>
                        </div>
                    </div>
                </div>
                <div class="col-md-3 col-5 d-flex align-items-center justify-content-end">
                    <div class="header-right">
                        <div class="support-wrap d-none d-xl-flex">
                            <img src="/Public/assets/images/headphone-2.svg" alt="" class="flex-shrink-0" style="height:44px;width:44px;" />
                            <div class="content">
                                <p class="call-us body-text-3">
                                    <span>Assistenza:</span>
                                    <asp:HyperLink ID="hlSupportPhoneHeader" runat="server" NavigateUrl="" CssClass="text-primary link-main body-md-2">
                                        <asp:Literal ID="litSupportPhoneHeader" runat="server" />
                                    </asp:HyperLink>
                                </p>
                                <p class="mail-us body-text-3">
                                    Email:
                                    <asp:HyperLink ID="hlSupportEmailHeader" runat="server" NavigateUrl="" CssClass="text-secondary link-main">
                                        <asp:Literal ID="litSupportEmailHeader" runat="server" />
                                    </asp:HyperLink>
                                </p>
                            </div>
                        </div>
                        <ul class="nav-icon justify-content-xl-center d-xl-none">
                            <li class="nav-account">
                                <a id="lnkAccountMobile" runat="server" href="/login.aspx" class="link nav-icon-item" aria-label="La tua Dashboard">
                                    <span><i class="icon icon-user"></i></span>
                                    <p class="body-small">Dashboard</p>
                                </a>
                            </li>
                            <li class="nav-cart">
                                <a href="carrello.aspx" class="link nav-icon-item" aria-label="Apri carrello" data-ks-mobile-cart data-bs-toggle="offcanvas" data-bs-target="#ksMiniCartCanvas" aria-controls="ksMiniCartCanvas">
                                    <span class="relative"><i class="icon icon-cart"></i><span class="count-box style-pst-2" data-ks-cart-count><asp:Label ID="lblCarrelloCountMobile" runat="server" Text="0" /></span></span>
                                    <p class="body-small">Carrello</p>
                                </a>
                            </li>
                            <li class="d-flex align-items-center d-xl-none">
                    <button type="button" class="mobile-button" data-bs-toggle="offcanvas" data-bs-target="#mobileMenu" aria-controls="mobileMenu" aria-label="Apri menu"><span></span></button>
                            </li>
                        </ul>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <div class="ks-mobile-search-area">
        <div class="container">
            <div class="form-search-product style-3 ks-search-shell" data-ks-search-form="mobile">
                <fieldset>
                    <asp:TextBox ID="tbCercaMobile" runat="server" ClientIDMode="Static" placeholder="Cerca prodotti, codici o EAN/GTIN" AutoCompleteType="Disabled" form="ksMobileSearchForm" />
                </fieldset>
                <button id="btnSearchMobile" type="submit" form="ksMobileSearchForm" class="btn-submit-form" aria-label="Cerca">
                    <i class="icon-search" aria-hidden="true"></i>
                </button>
                <span class="br-line type-vertical bg-line d-none d-sm-block"></span>
                <div class="select-category">
                    <asp:Label runat="server" AssociatedControlID="product_cat_mobile" CssClass="visually-hidden" Text="Ambito di ricerca" />
                    <asp:DropDownList ID="product_cat_mobile" runat="server" ClientIDMode="Static" EnableViewState="false" CssClass="dropdown_product_cat ks-search-category-select" form="ksMobileSearchForm" />
                </div>
                <div class="ks-search-suggest" id="ksSearchSuggestMobile" aria-live="polite"></div>
            </div>
        </div>
    </div>
    <div class="ks-guide-mobile-entry d-xl-none">
        <div class="container"><a href="Default.aspx#KsLocalAiSearch130" class="ks-guide-entry">Guida agli acquisti <span aria-hidden="true">&#8594;</span></a></div>
    </div>

    <div class="header-bottom bg-gray-5 d-none d-xl-block">
        <div class="container relative">
            <div class="row">
                <div class="col-xl-9 col-12">
                    <div class="header-bt-left ks-header-nav-shell">
                        <div class="nav-category-wrap ks-header-catalog-item ks-header-all-categories">
                            <a href="articoli.aspx" class="item-link nav-title btn-active ks-header-catalog-trigger" aria-label="Apri catalogo prodotti">
                                <i class="icon-menu-dots fs-20"></i>
                                <h6 class="title fw-semibold">Catalogo</h6>
                                <i class="icon icon-arrow-down"></i>
                            </a>
                            <nav class="category-menu sub-menu-container ks-header-catalog-menu" aria-label="Catalogo completo">
                                <div id="ksDesktopCategoryMenu" class="menu-category-menu-container ks-header-catalog-wrapper"<%= DesktopMenuAttributes %>>
                                    <ul class="megamenu ks-header-catalog-list">
                                        <asp:Literal ID="litDesktopCatalogMegaMenu" runat="server" EnableViewState="false" />
                                    </ul>
                                </div>
                            </nav>
                        </div>
                        <nav class="main-nav-menu">
                            <ul class="nav-list">
                                <li class="nav-item<%= MainNavActive("home") %> pst-unset"><a href="Default.aspx" class="item-link link body-md-2"<%= MainNavCurrent("home") %>><span>Home</span></a></li>
                                <li class="nav-item<%= MainNavActive("offers") %>"><a href="articoli.aspx?inpromo=1" class="item-link body-md-2"<%= MainNavCurrent("offers") %>><span>Offerte</span></a></li>
                                <li class="nav-item"><a href="Default.aspx#KsLocalAiSearch130" class="item-link body-md-2 ks-guide-entry">Guida agli acquisti</a></li>
                                <li class="nav-item<%= MainNavActive("contact") %>"><a href="Contattaci.aspx" class="item-link body-md-2"<%= MainNavCurrent("contact") %>><span>Contatti</span></a></li>
                            </ul>
                        </nav>
                    </div>
                </div>
                <div class="col-xl-3 d-none d-xl-flex align-items-center justify-content-end">
                    <div class="header-bt-right">
                        <ul class="nav-icon style-2">
                            <li>
                                <a href="#compare" class="link link-fill nav-icon-item relative" id="ksCompareHeaderLink" data-bs-toggle="offcanvas" data-bs-target="#compare" aria-controls="compare">
                                    <i class="icon-compare1 text-main fs-26 link"></i>
                                    <span class="count-box style-pst-2 d-none d-xxl-flex" id="ksCompareCount">0</span>
                                </a>
                            </li>
                            <li>
                                <a href="wishlist.aspx" class="link link-fill nav-icon-item relative">
                                    <i class="icon-hearth text-main fs-26 link"></i>
                                    <span class="count-box style-pst-2"><asp:Label ID="lblWishlistCount" runat="server" Text="0" Visible="true" /></span>
                                </a>
                            </li>
                            <li class="nav-shop-cart">
                                <a href="carrello.aspx" class="link link-fill nav-icon-item relative" data-bs-toggle="offcanvas" data-bs-target="#ksMiniCartCanvas" aria-controls="ksMiniCartCanvas" aria-label="Apri carrello">
                                    <i class="icon-cart text-main fs-26 link"></i>
                                    <span class="count-box style-pst-2" data-ks-cart-count><asp:Label ID="lblCarrelloCount" runat="server" Text="0" /></span>
                                </a>
                            </li>
                            <li class="d-none"><asp:Label ID="lblCarrelloTotale" runat="server" Text="0,00" /></li>
                        </ul>
                    </div>
                </div>
            </div>
        </div>
    </div>
    <asp:Literal ID="litDepartmentsBar" runat="server" EnableViewState="false" />
</header>

<div class="offcanvas offcanvas-start canvas-mb" tabindex="-1" id="mobileMenu" aria-labelledby="mobileMenuLabel">
    <div class="ks-mobile-menu-head">
        <h5 class="offcanvas-title" id="mobileMenuLabel">Menu</h5>
        <button type="button" class="icon-close btn-close-mb link" data-bs-dismiss="offcanvas" aria-label="Chiudi menu"></button>
    </div>
    <div class="logo-site">
        <a href="Default.aspx" aria-label="Home">
            <asp:Image ID="imgLogoDrawer" runat="server" AlternateText="KeepStore" CssClass="d-block" ImageUrl="" />
        </a>
    </div>
    <div class="mb-canvas-content">
        <div class="ks-mobile-catalog-toolbar" hidden>
            <button type="button" class="ks-mobile-catalog-back" aria-label="Torna ai settori" hidden><span aria-hidden="true">&#8592;</span> Indietro</button>
            <h6 class="ks-mobile-catalog-title" tabindex="-1" aria-live="polite">Catalogo</h6>
        </div>
        <div class="mb-body">
            <div class="mb-content-top">
                <ul class="nav-ul-mb content-append ks-mobile-primary-nav">
                    <li class="nav-mb-item ks-mobile-catalog-root">
                        <button type="button" class="mb-menu-link" data-bs-toggle="collapse" data-bs-target="#ks-mobile-catalog-root" aria-expanded="true" aria-controls="ks-mobile-catalog-root">
                            <span>Catalogo</span>
                            <span class="btn-open-sub" aria-hidden="true"></span>
                        </button>
                        <div id="ks-mobile-catalog-root" class="collapse show"><ul class="sub-nav-menu ks-mobile-catalog-list"><asp:Repeater ID="rptNavSettoriMobile" runat="server" EnableViewState="false" OnItemDataBound="rptNavSettoriMobile_ItemDataBound"><ItemTemplate><li class="nav-mb-item ks-mobile-sector-item"><asp:PlaceHolder runat="server" Visible='<%# MobileHasChildren(Container.DataItem) %>'><button type="button"<%# MobilePathAttributes(Container.DataItem, "branch") %> class="sub-nav-link collapsed" data-bs-toggle="collapse" data-bs-target='#ks-mobile-sector-<%# Eval("Id") %>' aria-expanded="false" aria-controls='ks-mobile-sector-<%# Eval("Id") %>'><span class="ks-mobile-nav-entry"><span class='<%# MobileSectorMediaClass(Eval("ImgUrl")) %>'><%# RenderMobileSectorImage(Eval("ImgUrl"), Eval("Descrizione")) %></span><span class="ks-mobile-nav-label"><%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione"))) %></span></span><span class="btn-open-sub" aria-hidden="true"></span></button><div id='ks-mobile-sector-<%# Eval("Id") %>' class="collapse"><ul class="sub-nav-menu"><li><a class="sub-nav-link"<%# MobilePathAttributes(Container.DataItem, "all") %> href='<%# Eval("DefaultUrl") %>'>Tutto in <%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione"))) %></a></li><asp:Repeater ID="rptNavCategorieMobile" runat="server" EnableViewState="false" OnItemDataBound="rptNavCategorieMobile_ItemDataBound"><ItemTemplate><li class="nav-mb-item ks-mobile-category-item"><asp:PlaceHolder runat="server" Visible='<%# MobileHasChildren(Container.DataItem) %>'><button type="button"<%# MobilePathAttributes(Container.DataItem, "branch") %> class="sub-nav-link collapsed" data-bs-toggle="collapse" data-bs-target='#ks-mobile-category-<%# Eval("Id") %>' aria-expanded="false" aria-controls='ks-mobile-category-<%# Eval("Id") %>'><span><%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione"))) %></span><span class="btn-open-sub" aria-hidden="true"></span></button><div id='ks-mobile-category-<%# Eval("Id") %>' class="collapse"><ul class="sub-nav-menu sub-menu-level-2"><li><a class="sub-nav-link body-md-2"<%# MobilePathAttributes(Container.DataItem, "all") %> href='<%# Eval("DefaultUrl") %>'>Tutto in <%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione"))) %></a></li><asp:Repeater ID="rptNavTipologieMobile" runat="server" EnableViewState="false"><ItemTemplate><li class="nav-mb-item ks-mobile-tipology-item"><a class="sub-nav-link body-md-2"<%# MobilePathAttributes(Container.DataItem, "leaf") %> href='<%# Eval("DefaultUrl") %>'><%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione"))) %></a></li></ItemTemplate></asp:Repeater></ul></div></asp:PlaceHolder><asp:PlaceHolder runat="server" Visible='<%# Not MobileHasChildren(Container.DataItem) %>'><a class="sub-nav-link ks-mobile-direct-link"<%# MobilePathAttributes(Container.DataItem, "leaf") %> href='<%# Eval("DefaultUrl") %>'><span><%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione"))) %></span></a></asp:PlaceHolder></li></ItemTemplate></asp:Repeater></ul></div></asp:PlaceHolder><asp:PlaceHolder runat="server" Visible='<%# Not MobileHasChildren(Container.DataItem) %>'><a class="sub-nav-link ks-mobile-direct-link"<%# MobilePathAttributes(Container.DataItem, "leaf") %> href='<%# Eval("DefaultUrl") %>'><span class="ks-mobile-nav-entry"><span class='<%# MobileSectorMediaClass(Eval("ImgUrl")) %>'><%# RenderMobileSectorImage(Eval("ImgUrl"), Eval("Descrizione")) %></span><span class="ks-mobile-nav-label"><%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione"))) %></span></span></a></asp:PlaceHolder></li></ItemTemplate></asp:Repeater></ul></div>
                    </li>
                    <li class="nav-mb-item"><a href="Default.aspx" class="mb-menu-link"<%= MainNavCurrent("home") %>><span>Home</span></a></li>
                    <li class="nav-mb-item"><a href="Contattaci.aspx" class="mb-menu-link"<%= MainNavCurrent("contact") %>><span>Contatti</span></a></li>
                </ul>
            </div>
        <div class="mb-bottom">
            <div class="bottom-bar-language bar-lang">
                <div class="tf-curs">
                    <select class="image-select center style-default type-cur" aria-label="Valuta" disabled="disabled">
                        <option selected>EUR</option>
                    </select>
                </div>
                <div class="tf-lans">
                    <select class="image-select center style-default type-lan" aria-label="Lingua" id="ksLanguageSelectMobile" data-ks-language>
                        <option value="it" selected>Italiano</option>
                    </select>
                </div>
            </div>
        </div>
        </div>
        <!-- ks-mobile-services -->
        <ul class="nav-ul-mb ks-mobile-utility-nav" aria-label="Servizi">
            <li class="nav-mb-item"><a href="articoli.aspx?inpromo=1" class="mb-menu-link"<%= MainNavCurrent("offers") %>><i class="icon-fire" aria-hidden="true"></i><span>Offerte</span></a></li>
            <li class="nav-mb-item"><a id="lnkAccountMobileButton" href="myaccount.aspx" runat="server" class="mb-menu-link"><i class="icon-user" aria-hidden="true"></i><span>Account</span></a></li>
            <li class="nav-mb-item"><a href="wishlist.aspx" class="mb-menu-link"><i class="icon-hearth" aria-hidden="true"></i><span>Wishlist</span></a></li>
            <li class="nav-mb-item"><a href="#compare" data-bs-toggle="offcanvas" data-bs-target="#compare" aria-controls="compare" class="mb-menu-link"><i class="icon-compare1" aria-hidden="true"></i><span>Confronta</span></a></li>
        </ul>
        <!-- /ks-mobile-services -->
    </div>
</div>
<noscript><style>@media(max-width:1199px){#mobileMenu{position:static;visibility:visible;transform:none;width:100%;height:auto}#mobileMenu .mb-canvas-content{height:auto}#mobileMenu .collapse{display:block}#mobileMenu .btn-close-mb{display:none}}</style></noscript>
