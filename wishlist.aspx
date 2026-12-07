<%@ Page Language="VB" MasterPageFile="~/Page.master" AutoEventWireup="false" CodeFile="wishlist.aspx.vb" Inherits="wishlist" MaintainScrollPositionOnPostback="true" %>
<asp:Content ID="TitleContent" ContentPlaceHolderID="TitleContent" runat="server">
    Wishlist
</asp:Content>
<asp:Content ID="HeadContent" ContentPlaceHolderID="HeadContent" runat="server">
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/catalog-filters-ui.css") %>?v=20261114-filter-buttons1a" />
    <%-- WISHLIST-UNAVAILABLE-BUY-1A: pulsante del carrello spento riconoscibile e motivo scritto accanto. --%>
    <style id="ksWishlistUnavailableStyles">
        .tf-table-wishlist .wishlist-item_action .ks-btn-image:disabled { opacity: .35; cursor: not-allowed; }
        .tf-table-wishlist .wishlist-item_action .ks-wl-unavailable { font-size: 14px; font-weight: 600; line-height: 1.3; color: #b42318; }
    </style>
    <style id="ksWishlistStockStyles">
        /* WISHLIST-STOCK-DISPLAY-1A: nella cella della tabella etichette e stato del blocco di disponibilita restano interi (con
           overflow-wrap:anywhere del blocco la colonna automatica si stringeva fino a "Disponibil-i" e "Non disponibi-le"). */
        .tf-table-wishlist td.wishlist-item_stock .ks-availability__label,
        .tf-table-wishlist td.wishlist-item_stock .ks-availability__status-text { white-space: nowrap; }
    </style>
    <%-- WISHLIST-MOBILE-CARDS-1A: sotto 1200 px ogni riga di dati e una scheda. Prima la tabella del tema scorreva in orizzontale
         (sotto 992) o usciva dalla colonna dell'account (992-1199: larghezze fisse 200/150/200 del tema), con disponibilita,
         quantita e carrello fuori dallo schermo. Solo le righe ks-wl-row: intestazione nel thead e pager restano fuori. --%>
    <style id="ksWishlistCardStyles">
        @media (max-width: 1199.98px) {
            .ks-myaccount .tf-table-wishlist { display: block; width: 100%; overflow: visible; border: 0; }
            .ks-myaccount .tf-table-wishlist > thead { position: absolute; width: 1px; height: 1px; padding: 0; margin: -1px; overflow: hidden; clip: rect(0, 0, 0, 0); white-space: nowrap; border: 0; }
            .ks-myaccount .tf-table-wishlist > tbody { display: block; width: 100%; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row { display: grid; grid-template-columns: 76px minmax(0, 1fr) 44px; grid-template-areas: "image info remove" "image price remove" "stock stock stock" "action action action"; gap: 8px 12px; margin: 0 0 12px; padding: 12px; border: 1px solid #e0e0e0; border-radius: 12px; background: #fff; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td { display: block; width: auto; min-width: 0; max-width: 100%; padding: 0; border: 0; white-space: normal; text-align: left; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_remove { grid-area: remove; justify-self: end; align-self: start; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_image { grid-area: image; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_image img { display: block; width: 76px; max-width: 100%; height: auto; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_info { grid-area: info; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_price { grid-area: price; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_stock { grid-area: stock; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_action { grid-area: action; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_remove > a { display: inline-flex; align-items: center; justify-content: center; width: 44px; height: 44px; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_action > div.d-flex { flex-direction: row !important; flex-wrap: wrap; align-items: center !important; gap: 8px 12px !important; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_action .ks-btn-image { width: 44px; height: 44px; padding: 6px; box-sizing: border-box; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_action .ks-qty { width: 72px; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_action span.aspNetDisabled { display: inline-flex; align-items: center; }
            .ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row > td.wishlist-item_action input[type="checkbox"] + label { display: inline-flex; align-items: center; min-height: 44px; min-width: 44px; padding: 0 8px; margin: 0; cursor: pointer; }
        }
        .tf-table-wishlist td.wishlist-item_action input[type="checkbox"] + label { margin: 0 0 0 4px; cursor: pointer; }
    </style>
</asp:Content>
<asp:Content ID="Content1" ContentPlaceHolderID="MainContent" Runat="Server">
<div class="ks-myaccount">

        <!-- Breadcrumb -->
        <div class="tf-sp-1 pb-0">
        <div class="container">
            <div class="tf-breadcrumb-wrap">
                <div class="tf-breadcrumb-list">
                    <a href="Default.aspx" class="text">Home</a>
                    <i class="icon icon-arrow-right"></i>
                    <a href="myaccount.aspx" class="text">Dashboard</a>
                    <i class="icon icon-arrow-right"></i>
                    <span class="text">Wishlist</span>
                </div>
            </div>
        </div>
    </div>

        <!-- My Account -->
        <section class="tf-sp-2">
            <div class="container">
                <div class="row">
                    <!-- Content -->
                    <div class="col-12">
<asp:SqlDataSource ID="sdsArticoli" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
        ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
        SelectCommand="SELECT id, Codice, Descrizione1, PrezzoAcquisto, Img1, DescrizioneLunga FROM varticolibase ORDER BY NoPromo DESC, Codice, Descrizione1"
        EnableViewState="False">
    </asp:SqlDataSource>
                        <!-- Wishlist -->
                        <div class="tf-section-heading mb-4 d-flex flex-wrap justify-content-between align-items-center">
                <div>
                    <h1 class="heading mb-1 ks-page-title">Wishlist</h1>
                    <div class="body-md-2 text-main-2">
                        <asp:Label ID="lblTrovati" runat="server" Text="0" Font-Bold="True"></asp:Label>
                        <span> articoli</span>
                    </div>
                </div>

                <div class="d-flex flex-wrap align-items-center ks-wl-actions">

                    <% If Convert.ToString(Session("G2A")) = "1" Then%>
                        <asp:LinkButton ID="LB_cancella_tutta_wishlist" runat="server" CssClass="tf-btn btn-gray" CausesValidation="false">
                            <span class="text-white">Svuota wishlist</span>
                        </asp:LinkButton>
                    <% End If %>

                    <%-- WISHLIST-MULTI-ADD-BUTTON-1A: pulsante di testo (prima ImageButton con un'immagine mai esistita). --%>
                    <asp:Button ID="Selezione_Multipla" runat="server" CssClass="tf-btn btn-line"
                        CausesValidation="false" UseSubmitBehavior="true"
                        Text="Aggiungi selezionati al carrello"
                        OnClick="Selezione_Multipla_Click" />

                    <% If Convert.ToString(Session("genera_html_mail")) = "1" Then%>
                        <asp:LinkButton ID="LB_crea_html" runat="server" CssClass="tf-btn btn-gray" CausesValidation="false">
                            <span class="text-white">Crea HTML</span>
                        </asp:LinkButton>
                    <% End If %>

                </div>
            </div>

            
                        <%-- WISHLIST-FORM-STATE-1A: messaggi delle aggiunte fuori da phTable, cosi si vedono anche con la wishlist vuota. --%>
                        <asp:PlaceHolder ID="phFeedback" runat="server" />
                        <asp:PlaceHolder ID="phEmpty" runat="server" Visible="false">
                            <div class="tf-page-title style-2 mb_30">
                                <div class="heading text-center">La tua wishlist è vuota</div>
                                <p class="text text-center mt-2">Aggiungi un prodotto alla wishlist per ritrovarlo rapidamente qui.</p>
                                <div class="text-center mt-4">
                                    <a class="tf-btn btn-fill" href="articoli.aspx">Vai al catalogo</a>
                                </div>
                            </div>
                        </asp:PlaceHolder>

                        <asp:PlaceHolder ID="phTable" runat="server">
<div class="tf-wishlist">
                <asp:GridView ID="GridView1" runat="server" AutoGenerateColumns="False" DataKeyNames="id"
                    DataSourceID="sdsArticoli" AllowPaging="True" GridLines="None" CellPadding="0"
                    Width="100%" ShowHeader="True" CssClass="tf-table-wishlist ks-table-clean">

                    <Columns>

                        <asp:TemplateField>
                            <HeaderStyle CssClass="wishlist-item_remove" />
                            <ItemStyle CssClass="wishlist-item_remove" />
                            <ItemTemplate>
                                <asp:LinkButton ID="BT_Rimuovi_wishlist" runat="server" EnableViewState="false" OnClick="BT_Rimuovi_wishlist_Click" CausesValidation="false"
                                    CssClass="link cs-pointer" Text="<i class='icon-close' aria-hidden='true'></i>"></asp:LinkButton>
                                <asp:Label ID="label_idArticolo" runat="server" Text='<%# Eval("id") %>' Visible="false"></asp:Label>
                            </ItemTemplate>
                        </asp:TemplateField>

                        <asp:TemplateField>
                            <HeaderStyle CssClass="wishlist-item_image" />
                            <ItemStyle CssClass="wishlist-item_image" />
                            <ItemTemplate>
                                <asp:HyperLink ID="HyperLink3" runat="server" aria-hidden="true" TabIndex="-1" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("id") %>'>
                                    <img alt="" class="lazyload" src='<%# CheckImg(Eval("Img1")) %>' data-src='<%# CheckImg(Eval("Img1")) %>' />
                                </asp:HyperLink>
                            </ItemTemplate>
                        </asp:TemplateField>

                        <asp:TemplateField HeaderText="Prodotto">
                            <HeaderStyle CssClass="wishlist-item_info" />
                            <ItemStyle CssClass="wishlist-item_info" />
                            <ItemTemplate>
                                <a class="text-line-clamp-2 body-md-2 fw-semibold text-secondary link"
                                    href='<%# "articolo.aspx?id=" & Eval("id") %>'>
                                    <%# TruncateText(Convert.ToString(Eval("Descrizione1")), 90) %>
                                </a>

                                <div class="body-small text-main-2 mt-1">
                                    <asp:Label ID="tagliecolori" runat="server"></asp:Label>
                                </div>

                                <asp:Label ID="lblID" runat="server" Text='<%# Eval("id") %>' Visible="false"></asp:Label>
                                <asp:TextBox ID="tbid" runat="server" Text='<%# Eval("id") %>' Visible="false" EnableViewState="false"></asp:TextBox>
                            </ItemTemplate>
                        </asp:TemplateField>

                        <asp:TemplateField HeaderText="Prezzo">
                            <HeaderStyle CssClass="wishlist-item_price" />
                            <ItemStyle CssClass="wishlist-item_price" />
                            <ItemTemplate>

                                <div class="price-wrap fw-medium"><%# WishlistPriceHtml(Container.DataItem) %></div>

                            </ItemTemplate>
                        </asp:TemplateField>

                        <asp:TemplateField HeaderText="Disponibilità">
                            <HeaderStyle CssClass="wishlist-item_stock" />
                            <ItemStyle CssClass="wishlist-item_stock" />
                            <ItemTemplate>
                                <asp:Literal ID="litWishlistAvailability" runat="server" Mode="PassThrough" EnableViewState="false" Text='<%# WishlistAvailabilityHtml(Container.DataItem) %>' />

                            </ItemTemplate>
                        </asp:TemplateField>

                        <asp:TemplateField HeaderText="Acquista">
                            <HeaderStyle CssClass="wishlist-item_action" />
                            <ItemStyle CssClass="wishlist-item_action" />
                            <ItemTemplate>

                                <asp:SqlDataSource ID="sdsSpedizioneGratis" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
                                    ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
                                    SelectCommand="SELECT SpedizioneGratis_Listini, SpedizioneGratis_Data_Inizio, SpedizioneGratis_Data_Fine, id FROM articoli WHERE (SpedizioneGratis_Listini LIKE CONCAT('%', @Param1, ';%')) AND (id = @Param2) AND (SpedizioneGratis_Data_Inizio <= CURDATE()) AND (SpedizioneGratis_Data_Fine >= CURDATE())">
                                    <SelectParameters>
                                        <asp:SessionParameter Name="Param1" SessionField="Listino" />
                                        <asp:ControlParameter ControlID="lblID" Name="Param2" PropertyName="Text" />
                                    </SelectParameters>
                                </asp:SqlDataSource>

                                <asp:GridView ID="GridView3" runat="server" AutoGenerateColumns="False" DataSourceID="sdsSpedizioneGratis" BorderWidth="0px" ShowHeader="False" CssClass="ks-hidden">
                                    <Columns>
                                        <asp:TemplateField>
                                            <ItemTemplate>
                                                <img style="border-width:0px; background-color:white; margin-top:5px;" src="Images/freeshipping.gif" title='Questo articolo verra' spedito GRATIS !!! fino al <%# Eval("SpedizioneGratis_Data_Fine","{0:d}") %>' alt="" />
                                            </ItemTemplate>
                                        </asp:TemplateField>
                                    </Columns>

                    <EmptyDataTemplate>
                        <div class='tf-empty-state text-center py-5'>
                            <div class='heading'>La tua wishlist è vuota</div>
                            <p class='text-main-2 mt-2'>Aggiungi articoli che ti interessano per ritrovarli qui rapidamente.</p>
                            <div class='mt-4'>
                                <a class='tf-btn btn-fill' href='articoli.aspx'>Vai al catalogo</a>
                            </div>
                        </div>
                    </EmptyDataTemplate>

                </asp:GridView>

                                <div class="d-flex flex-column align-items-end gap-2">
                                    <div class="d-flex align-items-center gap-2">
                                        <asp:TextBox ID="tbQuantita" runat="server" Text="1" CssClass="ks-qty" EnableViewState="false" />
                                        <asp:CheckBox ID="CheckBox_SelezioneMultipla" runat="server" Text="Seleziona" EnableViewState="false" />
                                    </div>

                                    <asp:ImageButton ID="ImageButton1" runat="server" EnableViewState="false" ImageUrl="Images/cart.png" ToolTip="Aggiungi al Carrello" OnClick="ImageButton1_Click"
                                        CssClass="ks-btn-image" CausesValidation="false" />
                                    <asp:Label ID="lblWishlistUnavailable" runat="server" Visible="false" CssClass="ks-wl-unavailable" Text="Non disponibile" />

                                    <asp:RequiredFieldValidator ID="RequiredFieldValidator2" runat="server" ControlToValidate="tbQuantita" Display="Dynamic" ErrorMessage="!" SetFocusOnError="True"></asp:RequiredFieldValidator>
                                    <asp:CompareValidator ID="CompareValidator2" runat="server" ControlToValidate="tbQuantita" Display="Dynamic" ErrorMessage="!" Operator="GreaterThan" SetFocusOnError="True" Type="Integer" ValueToCompare="0"></asp:CompareValidator>
                                </div>

                            </ItemTemplate>
                        </asp:TemplateField>

                    </Columns>

                    <RowStyle CssClass="ks-wl-row" />
                    <PagerStyle CssClass="nav" />
                </asp:GridView>

                <%-- WISHLIST-QTY-ENTER-1A: Invio nella quantita o sulla casella di una riga non invia il modulo (il primo submit e la
                     ricerca dell'intestazione: si apriva il catalogo e spunte e quantita si perdevano). Si aggiunge solo con i pulsanti. --%>
                <script id="ksWishlistEnterGuard">
                    (function () {
                        var table = document.querySelector('.ks-myaccount table.tf-table-wishlist');
                        if (!table || table.getAttribute('data-ks-enter-guard') === '1') return;
                        table.setAttribute('data-ks-enter-guard', '1');
                        var guard = 'td.wishlist-item_action input.ks-qty, td.wishlist-item_action input[type=checkbox]';
                        table.addEventListener('keydown', function (event) {
                            if (event.key !== 'Enter' && event.keyCode !== 13) return;
                            if (event.isComposing || event.keyCode === 229) return;
                            if (event.defaultPrevented) return;
                            var target = event.target;
                            if (!target || !target.matches || !target.matches(guard)) return;
                            event.preventDefault();
                        });
                    })();
                </script>

            </div>

            <div class="mt-3">
                <asp:Label ID="lblPrezzi" runat="server" Text="*Prezzi" CssClass="body-small text-main-2"></asp:Label>
                <asp:Label ID="lblLinee" runat="server" Text="0" Visible="false"></asp:Label>
            </div>

                        </asp:PlaceHolder>

                        <!-- /Wishlist -->

                    </div>
                </div>
            </div>
        </section>
</div>
</asp:Content>
