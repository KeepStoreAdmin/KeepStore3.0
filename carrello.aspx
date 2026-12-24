<%@ Page Language="VB" MasterPageFile="~/Page.master" AutoEventWireup="false" CodeFile="carrello.aspx.vb" Inherits="carrello" Debug="false" Culture="it-IT" UICulture="it-IT"%>

<%@ Register Assembly="ConwayControls" Namespace="ConwayControls.Web" TagPrefix="ccwc" %>




<asp:Content ID="TitleContent" ContentPlaceHolderID="TitleContent" runat="server">
    Carrello
</asp:Content>

<asp:Content ID="ContentHead" ContentPlaceHolderID="HeadContent" runat="server">
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/cart-ui.css") & "?v=20261224-cart-clarity-1a" %>" />
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/banner-site.css") & "?v=20261223-cart1a" %>" />
            <script src="<%= ThemeManager.Asset("js/cart-ui.js") & "?v=20260914-cart-history-stockerror-minicart-ux-1a-rev2" %>" defer></script>
    <script src="<%= ThemeManager.Asset("js/checkout-ui.js") & "?v=20261001-cart-conversion1a" %>" defer></script>
    <script src="<%= ThemeManager.Asset("js/ks-cart-bar.js") & "?v=20261224-cart-clarity-1a" %>" defer></script>
    <script src="<%= ThemeManager.Asset("js/ks-checkout-place.js") & "?v=20261224-checkout-steps-1a" %>" defer></script>
    <script src="<%= ThemeManager.Asset("js/banner-click.js") & "?v=20261223-click1a" %>" data-endpoint="<%= ResolveUrl("~/banner-click.ashx") %>" defer></script>

</asp:Content>
<asp:Content ID="Content2" ContentPlaceHolderID="MainContent" Runat="Server">

    <asp:ScriptManager ID="ScriptManager1" runat="server" />
    
        <asp:Panel ID="PanelDestinazione" runat="server" Style="display: none">
            <div id="Div1" class="checkout_box_500">
                <div id="Div2" style="margin: 0px 20px; padding-top: 15px; height: 500px;">
                    <h2>
                        <asp:Label ID="lblIntestDestinazione" runat="server"></asp:Label>
                    </h2>
                    <hr size="0" />
                    <div>
                        <div>
                            <br />
                            <label for="rdoExisting">Già esiste una seconda destinazione predefinita. 
                            Sostituirla con questa?</label>
                        </div>
                        <div class="inputcontainer">
                            <p style="text-align: center">
                                <br />
                                <asp:ImageButton runat="server" ID="ImgBtnDestinazioneSi" ImageUrl="/Public/assets/images/ico/modalok.svg" TITLE="SI" STYLE="cursor:pointer;" />
                                &nbsp;
                                <asp:ImageButton runat="server" ID="ImgBtnDestinazioneNo" ImageUrl="/Public/assets/images/ico/modalno.svg" TITLE="NO" STYLE="cursor:pointer;" />
                            </p>
                        </div>
                    </div>
                    
                </div>
            </div>
        </asp:Panel>
        <asp:LinkButton ID="dummy2" runat="server"></asp:LinkButton>


    <!-- NOTE: rimosso frammento di markup corrotto rimasto da una migrazione precedente (carattere di controllo). -->

    <section class="s-shoping-cart tf-sp-2 ks-cart-page ks-cart-modern <%= If(IsCartEmptyState(), "ks-cart-is-empty", If(IsCheckoutConfirmStep(), "ks-cart-step-confirm", If(IsCheckoutStepVisible(), "ks-cart-step-checkout", "ks-cart-step-cart"))) %><%= If(CartReadUnavailablePanel.Visible, " ks-cart-read-unavailable", "") %>" data-iva-tipo="<%= If(Convert.ToString(Me.Session("IvaTipo")) = "1", "1", "2") %>">
        <div class="container">

            <nav class="checkout-status tf-sp-2 pt-0" aria-label="Fasi dell'ordine">
                <div class="checkout-wrap">
                    <span class="checkout-bar <%= CheckoutStatusBarClass() %>" aria-hidden="true"></span>
                    <div class="step-payment">
                        <span class="icon">
                            <i class="icon-shop-cart-1" aria-hidden="true"></i>
                        </span>
                        <asp:LinkButton ID="lnkCheckoutStep1" runat="server" CausesValidation="false" CssClass="link body-text-3 ks-checkout-step-link" OnClick="lnkCheckoutStep1_Click">Carrello</asp:LinkButton>
                    </div>
                    <div class="step-payment">
                        <span class="icon">
                            <i class="icon-shop-cart-2" aria-hidden="true"></i>
                        </span>
                        <asp:LinkButton ID="lnkCheckoutStep2" runat="server" CausesValidation="false" CssClass="link body-text-3 ks-checkout-step-link" OnClick="lnkCheckoutStep2_Click">Spedizione e pagamento</asp:LinkButton>
                    </div>
                    <div class="step-payment">
                        <span class="icon">
                            <i class="icon-shop-cart-3" aria-hidden="true"></i>
                        </span>
                        <asp:LinkButton ID="lnkCheckoutStep3" runat="server" CausesValidation="false" CssClass="link body-text-3 ks-checkout-step-link" OnClick="lnkCheckoutStep3_Click">Riepilogo ordine</asp:LinkButton>
                    </div>
                </div>
            </nav>
            <noscript>
                <p class="mb-3"><a href="carrello.aspx" class="tf-btn btn-gray">Torna al carrello</a></p>
            </noscript>

            <div class="heading-section mb-3">
                <h1 class="heading"><% If IsCheckoutConfirmStep() Then %>Riepilogo ordine<% ElseIf IsCheckoutStepVisible() Then %>Spedizione e pagamento<% Else %>Il tuo carrello<% End If %></h1>
                <p class="ks-cart-step-intro"><% If IsCheckoutConfirmStep() Then %>Un ultimo controllo dei dati e degli importi prima di inviare l'ordine.<% ElseIf IsCheckoutStepVisible() Then %>Scegli come ricevere i prodotti e come pagare. Puoi rivedere tutto prima dell'invio.<% Else %>Controlla i prodotti e le quantità, poi continua con la consegna.<% End If %></p>
                <div class="body-text-3 ks-cart-heading-meta">
                    <asp:Label ID="lblArticoli" runat="server" Text="" Font-Bold="true" ForeColor="#E12825" CssClass="ks-cart-heading-count" data-ks-cart-heading-count="true"></asp:Label>
                    <asp:Label ID="lblPresenti" runat="server" Text=""></asp:Label>
                    <asp:Label ID="lblPrezzi" runat="server" Text="" CssClass="ks-cart-price-note"></asp:Label>
                </div>
            </div>

            <asp:Panel ID="pnlCartRecovery" runat="server" ClientIDMode="Static" CssClass="ks-alert ks-cart-recovery" hidden="hidden" role="status" aria-live="polite" aria-labelledby="ksCartRecoveryTitle" tabindex="-1" data-ks-cart-recovery="true">
                <strong id="ksCartRecoveryTitle" data-ks-cart-recovery-title><asp:Literal ID="litCartRecoveryTitle" runat="server" /></strong>
                <p data-ks-cart-recovery-message><asp:Literal ID="litCartRecoveryMessage" runat="server" /></p>
                <asp:HyperLink ID="lnkCartRecoveryOrders" runat="server" Visible="false" NavigateUrl="~/documenti.aspx?t=4" CssClass="tf-btn btn-gray mt-2" Text="I miei ordini" />
            </asp:Panel>

            <asp:Panel ID="pnlPaymentGuide" runat="server" Visible="false" CssClass="ks-pay-guide">
                <asp:PlaceHolder ID="phGuideRetry" runat="server" Visible="false">
                    <section class="ks-pay-guide__card ks-pay-guide__card--retry" role="alert" aria-labelledby="ksPayGuideRetryTitle">
                        <div class="ks-pay-guide__notice">
                            <span class="ks-pay-guide__icon" aria-hidden="true">
                                <svg viewBox="0 0 24 24" focusable="false" aria-hidden="true"><rect x="2.5" y="5" width="19" height="14" rx="2.5" /><path d="M2.5 10h19" /><path d="M14.2 13.4l3.6 3.6m0-3.6l-3.6 3.6" /></svg>
                            </span>
                            <div class="ks-pay-guide__text">
                                <h2 id="ksPayGuideRetryTitle">Il pagamento non è andato a buon fine</h2>
                                <p class="ks-pay-guide__lead"><asp:Literal ID="litPaymentGuideMessageRetry" runat="server" /></p>
                            </div>
                        </div>
                        <ol class="ks-pay-guide__steps">
                            <li><strong>Il carrello è al sicuro</strong><span>Gli articoli sono ancora nel carrello: non devi rifare niente.</span></li>
                            <li><strong>Scegli come pagare</strong><span>Puoi riprovare con PayPal oppure scegliere un altro metodo di pagamento.</span></li>
                            <li><strong>Conferma</strong><span>Controlla il riepilogo e conferma il pagamento.</span></li>
                        </ol>
                        <div class="ks-pay-guide__actions">
                            <a class="tf-btn ks-pay-guide__btn" href="carrello.aspx?payguide=1" data-ks-pay-guide-action="retry">Riprova il pagamento</a>
                            <a class="tf-btn btn-gray ks-pay-guide__btn" href="carrello.aspx?payguide=1" data-ks-pay-guide-action="change">Cambia metodo di pagamento</a>
                        </div>
                    </section>
                </asp:PlaceHolder>
                <asp:PlaceHolder ID="phGuideWait" runat="server" Visible="false">
                    <section class="ks-pay-guide__card ks-pay-guide__card--wait" role="status" aria-labelledby="ksPayGuideWaitTitle">
                        <div class="ks-pay-guide__notice">
                            <span class="ks-pay-guide__icon" aria-hidden="true">
                                <svg viewBox="0 0 24 24" focusable="false" aria-hidden="true"><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3 2" /></svg>
                            </span>
                            <div class="ks-pay-guide__text">
                                <h2 id="ksPayGuideWaitTitle">Stiamo verificando il pagamento</h2>
                                <p class="ks-pay-guide__lead"><asp:Literal ID="litPaymentGuideMessageWait" runat="server" /></p>
                            </div>
                        </div>
                        <ol class="ks-pay-guide__steps">
                            <li><strong>Stiamo controllando</strong><span>PayPal ci sta confermando l'esito del pagamento.</span></li>
                            <li><strong>Non ripetere il pagamento</strong><span>Aspetta qualche minuto: lo stato si aggiorna da solo.</span></li>
                            <li><strong>Controlla i tuoi ordini</strong><span>Se l'ordine è stato registrato lo trovi in «I miei ordini».</span></li>
                        </ol>
                        <div class="ks-pay-guide__actions">
                            <a class="tf-btn btn-gray ks-pay-guide__btn" href="documenti.aspx?t=4">Vai a «I miei ordini»</a>
                        </div>
                    </section>
                </asp:PlaceHolder>
                <asp:PlaceHolder ID="phGuideContact" runat="server" Visible="false">
                    <section class="ks-pay-guide__card ks-pay-guide__card--contact" role="alert" aria-labelledby="ksPayGuideContactTitle">
                        <div class="ks-pay-guide__notice">
                            <span class="ks-pay-guide__icon" aria-hidden="true">
                                <svg viewBox="0 0 24 24" focusable="false" aria-hidden="true"><path d="M4 13a8 8 0 0 1 16 0" /><path d="M4 13v3a2 2 0 0 0 2 2h1v-6H6a2 2 0 0 0-2 1Z" /><path d="M20 13v3a2 2 0 0 1-2 2h-1v-6h1a2 2 0 0 1 2 1Z" /><path d="M18 18c0 1.7-1.6 3-4 3h-2" /></svg>
                            </span>
                            <div class="ks-pay-guide__text">
                                <h2 id="ksPayGuideContactTitle">Serve una verifica del pagamento</h2>
                                <p class="ks-pay-guide__lead"><asp:Literal ID="litPaymentGuideMessageContact" runat="server" /></p>
                            </div>
                        </div>
                        <ol class="ks-pay-guide__steps">
                            <li><strong>Serve una verifica</strong><span>Controlliamo il pagamento insieme a te.</span></li>
                            <li><strong>Aspetta la nostra risposta</strong><span>Non inviare un nuovo pagamento finché non ti rispondiamo.</span></li>
                            <li><strong>Scrivici</strong><span>Indica la data e l'importo dell'ordine: ti rispondiamo il prima possibile.</span></li>
                        </ol>
                        <div class="ks-pay-guide__actions">
                            <a class="tf-btn ks-pay-guide__btn" href="Contattaci.aspx">Contatta l'assistenza</a>
                        </div>
                    </section>
                </asp:PlaceHolder>
            </asp:Panel>

            <asp:Panel ID="pnlCartPriceRevalidation" runat="server" CssClass="ks-alert ks-alert-warning ks-price-revalidation-alert" Visible="false">
                <div class="ks-cart-conditions-heading">Prezzi e condizioni del carrello</div>
                <asp:Literal ID="litCartPriceRevalidation" runat="server" />
            </asp:Panel>

            <asp:Panel ID="pnlCheckoutSubmitError" runat="server" ClientIDMode="Static" Visible="false" EnableViewState="false" CssClass="ks-alert ks-alert-danger mb-3" role="alert" aria-live="assertive" tabindex="-1">
                <strong>Ordine non inviato.</strong>
                <span class="d-block mt-1"><asp:Literal ID="litCheckoutSubmitError" runat="server" /></span>
                <asp:ValidationSummary ID="vsCheckoutSubmit" runat="server" ValidationGroup="checkoutSubmit" CssClass="mt-2" HeaderText="Controlla prima di riprovare:" />
            </asp:Panel>

            <span id="ksCartStockError" aria-hidden="true"></span>
            <asp:Panel ID="pnlOrderInventoryAvailability" runat="server" ClientIDMode="Static" CssClass="ks-order-inventory-alert" Visible="false" role="alert" aria-live="assertive" aria-labelledby="ksCartStockErrorTitle" tabindex="-1">
                <span class="ks-order-inventory-alert__icon" aria-hidden="true">
                    <svg viewBox="0 0 24 24" focusable="false">
                        <path d="M12 8v5m0 3.5v.1M10.1 3.9 2.3 17.4A2 2 0 0 0 4 20.4h16a2 2 0 0 0 1.7-3L13.9 3.9a2.2 2.2 0 0 0-3.8 0Z" />
                    </svg>
                </span>
                <div class="ks-order-inventory-alert__content">
                    <span class="ks-order-inventory-alert__eyebrow">Disponibilità aggiornata</span>
                    <h2 id="ksCartStockErrorTitle">Ordine non inviato</h2>
                    <asp:Literal ID="litOrderInventoryAvailability" runat="server" />
                </div>
            </asp:Panel>

            <asp:ObjectDataSource ID="sdsArticoli" runat="server"
                TypeName="CartAuthoritativeReadDataSource" SelectMethod="SelectStandardItems">
            </asp:ObjectDataSource>

            <asp:ObjectDataSource ID="sdsArticoli_Spedizione_Gratis" runat="server"
                TypeName="CartAuthoritativeReadDataSource" SelectMethod="SelectFreeShippingItems">
            </asp:ObjectDataSource>
            <span id="ksCartQuantityAsyncConfig" hidden="hidden"
                data-endpoint="<%= ResolveUrl("~/cart_quantity_async.aspx") %>"
                data-csrf="<%= System.Web.HttpUtility.HtmlAttributeEncode(CatalogAsyncCartSupport.GetOrCreateCsrfToken(System.Web.HttpContext.Current)) %>"
                data-iva-tipo="<%= If(Convert.ToString(Me.Session("IvaTipo")) = "1", "1", "2") %>"></span>
            <div id="ksCartSaveStatus" class="ks-cart-save-status" aria-hidden="true" hidden="hidden">
                <span class="ks-cart-save-status__icon"></span>
                <span data-ks-cart-save-message></span>
            </div>
            <div id="ksCartQuantityCommercialNotice" class="ks-cart-quantity-commercial-notice" role="status" hidden="hidden">
                <strong>Condizioni del carrello aggiornate</strong>
                <p>Uno o più prezzi o condizioni sono cambiati. Controlla le righe prima di continuare.</p>
            </div>
            <div class="ks-cart-stage-layout">
            <div class="ks-cart-stage-products">
            <div id="CartItemsWrap" runat="server" class="row g-4 ks-cart-step-cart-body">
                <div class="col-12">
                    <div class="form-discount ks-cart-form">
                    <div class="overflow-x-auto">
                        <table class="tf-table-page-cart">
                    <thead>
                        <tr>
                            <th scope="col">Prodotto</th>
                            <th scope="col">Prezzo</th>
                            <th scope="col">Q.tà</th>
                            <th scope="col">Totale</th>
                            <th scope="col"><span class="visually-hidden">Rimuovi</span></th>
                        </tr>
                    </thead>
                    <tbody>

                        <!-- Sezione degli Articoli Spediti GRATIS -->
                        <asp:Repeater ID="gvArticoliGratis" runat="server" DataSourceID="sdsArticoli_Spedizione_Gratis" OnItemCommand="gvArticoliGratis_ItemCommand" OnItemDataBound="CartInventoryItemDataBound">
                            <ItemTemplate>
                                <tr id="CartItemRow" runat="server" class="tf-cart-item"
                                    data-ks-cart-row-id='<%#: Eval("id") %>' data-ks-article-id='<%#: Eval("ArticoliId") %>' data-ks-tcid='<%#: Eval("TCId") %>'>
                                    <td class="tf-cart-item_product">
                                        <asp:HyperLink ID="HyperLink3" runat="server" CssClass="img-box" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("articoliid") & "&TCid=" & Eval("TCId") %>'>
                                            <asp:Image ID="Image2" runat="server" ImageUrl='<%# checkImg(Eval("img1")) %>' AlternateText='<%# Convert.ToString(Eval("Descrizione1")) %>' />
                                        </asp:HyperLink>
                                        <div class="cart-info">
                                            <asp:HyperLink ID="HyperLink5" runat="server" CssClass="cart-title body-md-2 fw-semibold link" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("articoliid") & "&TCid=" & Eval("TCId") %>'>
                                                <span class="ks-cart-title">
                                                    <asp:Label ID="Label2" runat="server" Text='<%#: Eval("MarcheDescrizione") %>' CssClass="ks-brand"></asp:Label>
                                                    <span><%#: Eval("Descrizione1") %></span>
                                                </span>
                                            </asp:HyperLink>

                                            <div class="variant-box" style='<%# If(String.IsNullOrWhiteSpace(Convert.ToString(Eval("taglia")) & Convert.ToString(Eval("colore"))), "display:none;", "") %>'>
                                                <p class="body-text-3">Variante:</p>
                                                <asp:Label ID="tagliecolori" runat="server" CssClass="body-text-3" Text='<%#: Eval("taglia") & " " & Eval("colore") %>'></asp:Label>
                                            </div>

                                            <div class="ks-cart-meta body-text-3 mt-1">
                                                <span>Codice: <asp:Label ID="Label3" runat="server" Text='<%#: Eval("Codice") %>' Font-Bold="true"></asp:Label></span>
                                            </div>
                                            <div class="ks-cart-availability mt-2"><%# AvailabilityDisplayHelper.BuildHtml(Container.DataItem, System.Web.HttpContext.Current) %></div>

                                            <span class="ks-cart-badge-free mt-2" data-ks-free-shipping-badge>Spedizione gratis</span>

                                            <!-- Hidden / technical fields (used by VB code-behind) -->
                                            <asp:TextBox ID="tbArtID" runat="server" Text='<%#: Eval("ArticoliID") %>' Visible="false"></asp:TextBox>
                                            <asp:TextBox ID="tbTCID" runat="server" Text='<%#: Eval("TCId") %>' Visible="false"></asp:TextBox>
                                            <asp:Label ID="lblIvaReverseCharge" runat="server" Text='<%# stampa_iva_applicata(If(IsDBNull(Eval("DescrizioneEsenzioneIva")), "", Eval("DescrizioneEsenzioneIva")),If(IsDBNull(Eval("DescrizioneIvaRC")), "", Eval("DescrizioneIvaRC"))) %>' Visible="true" Font-Size="7pt"></asp:Label>
                                            <asp:Label ID="lblValoreIva" runat="server" Text='<%#: Eval("Valoreiva") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="lblidIvaRC" runat="server" Text='<%#: Eval("IdIvaRC") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="lblPeso" runat="server" Text='<%#: Eval("PesoRiga") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="lblArrivo" runat="server" Text="" Visible="False"></asp:Label>
                                            <asp:Label ID="lblDispo" runat="server" Text='<%#: Eval("giacenza") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="Label7" runat="server" Text='<%#: Eval("Ean") %>' Visible="false"></asp:Label>
                                            <asp:Label ID="lblImp" runat="server" Text='<%#: Eval("Impegnata")%>' Visible="false"></asp:Label>
                                            <asp:Label ID="lbl" runat="server" Text='<%#: Eval("InOrdine")%>' Visible="false"></asp:Label>
                                            <asp:Image ID="imgDispo" runat="server" Visible="false" />
                                        </div>
                                    </td>

                                    <td data-cart-title="Prezzo unitario" class="tf-cart-item_price">
                                        <span class="ks-cart-mobile-label">Prezzo unitario</span>
                                        <p class="cart-price price-text fw-medium">
                                            <span class="ks-cart-server-value"><asp:Label ID="lblPrezzoIvato" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("PrezzoIvato")) %>'></asp:Label><asp:Label ID="lblPrezzo" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("Prezzo")) %>'></asp:Label></span>
                                            <span data-ks-cart-price-net><%# UiPriceFormatter.FormatStorefrontValue(Eval("Prezzo")) %></span>
                                            <span data-ks-cart-price-gross><%# UiPriceFormatter.FormatStorefrontValue(Eval("PrezzoIvato")) %></span>
                                        </p>
                                    </td>

                                    <td data-cart-title="Q.tà" class="tf-cart-item_quantity">
                                        <span class="ks-cart-mobile-label">Quantità</span>
                                        <div id="qtyWrap" runat="server" class="wg-quantity ks-wg-quantity">
                                            <button type="button" class="btn-quantity btn-decrease" aria-label='<%# CartRowLabelAttr("Diminuisci quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Diminuisci quantità") %>'><i class="icon icon-minus" aria-hidden="true"></i></button>
                                            <asp:TextBox ID="tbQta" runat="server" Text='<%#: Eval("qnt") %>' CssClass="quantity-product" TextMode="SingleLine" MaxLength="4" inputmode="numeric" pattern="[0-9]*" autocomplete="off" aria-label='<%# BuildCartRowLabel("Quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Quantità articolo") %>' />
                                            <button type="button" class="btn-quantity btn-increase" aria-label='<%# CartRowLabelAttr("Aumenta quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Aumenta quantità") %>'><i class="icon icon-plus" aria-hidden="true"></i></button>
                                        </div>
                                        <span class="ks-cart-qty-status" data-ks-cart-qty-status aria-live="polite"></span>
                                        <div class="mt-2">
                                            <asp:Button ID="LB_Aggiorna" CommandName="Aggiorna" runat="server" aria-label='<%# BuildCartRowLabel("Aggiorna quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Aggiorna quantità") %>' CausesValidation="false" UseSubmitBehavior="true" CssClass="link body-text-3 ks-cart-qty-fallback tf-btn btn-gray" Text="Aggiorna" />
                                        </div>
                                        <asp:TextBox ID="tbID" runat="server" Text='<%#: Eval("id") %>' Visible="false" />
                                    </td>

                                    <td data-cart-title="Totale riga" class="tf-cart-item_total">
                                        <span class="ks-cart-mobile-label">Totale riga</span>
                                        <p class="cart-total total-price price-text fw-medium">
                                            <span class="ks-cart-server-value"><asp:Label ID="lblImportoIvato" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("ImportoIvato")) %>'></asp:Label><asp:Label ID="lblImporto" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("Importo")) %>' Visible="false"></asp:Label></span>
                                            <span data-ks-cart-total-net><%# UiPriceFormatter.FormatStorefrontValue(Eval("Importo")) %></span>
                                            <span data-ks-cart-total-gross><%# UiPriceFormatter.FormatStorefrontValue(Eval("ImportoIvato")) %></span>
                                        </p>
                                    </td>

                                    <td data-cart-title="Rimuovi" class="ks-cart-remove-cell text-xxl-end">
                                        <button type="submit" form="ksNativeCartForm" name="ksCartAction" value='<%# BuildRemoveCartActionValue(Eval("id"), "free") %>'
                                            class="ks-cart-remove-button icon icon-close link border-0 bg-transparent" title='<%# CartRowLabelAttr("Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo") %>' aria-label='<%# CartRowLabelAttr("Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo") %>'><span class="visually-hidden"><%# CartRowLabelText("Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo") %></span></button>
                                    </td>
                                </tr>

                                <tr class="ks-cart-item-promo">
                                    <td colspan="5">
                                        <asp:SqlDataSource ID="sdsPromo" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>" ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
                                            SelectCommand="SELECT promo.ID, promo.TCid, promo.OfferteID, promo.OfferteDettagliId, promo.NListino, promo.Prezzo, promo.PrezzoIvato, promo.PrezzoPromo, promo.PrezzoPromoIvato, promo.OfferteQntMinima, promo.OfferteMultipli, promo.InOfferta, promo.OfferteDataInizio, promo.OfferteDataFine, promo.IdIvaRC, promo.ValoreIvaRC, promo.DescrizioneIvaRC FROM (SELECT DISTINCT ID, COALESCE(TCid,-1) AS TCid, OfferteID, OfferteDettagliId, NListino, Prezzo, PrezzoIvato, PrezzoPromo, PrezzoPromoIvato, OfferteQntMinima, OfferteMultipli, InOfferta, OfferteDataInizio, OfferteDataFine, IdIvaRC, ValoreIvaRC, DescrizioneIvaRC FROM vsuperarticoli WHERE ID=?ID AND NListino=?NListino AND COALESCE(TCid,-1)=?TCId AND COALESCE(InOfferta,0)=1 AND (OfferteDataInizio IS NULL OR OfferteDataInizio&lt;=CURDATE()) AND (OfferteDataFine IS NULL OR OfferteDataFine&gt;=CURDATE())) promo ORDER BY CASE WHEN COALESCE(promo.OfferteMultipli,0)=10 THEN 0 WHEN COALESCE(promo.OfferteQntMinima,0)&gt;0 THEN 1 WHEN COALESCE(promo.OfferteMultipli,0)&gt;0 THEN 2 ELSE 3 END, COALESCE(promo.OfferteMultipli,0) ASC, COALESCE(promo.OfferteQntMinima,0) ASC, promo.PrezzoPromo DESC, promo.OfferteDettagliId, promo.TCid, promo.NListino, promo.OfferteID, promo.ID, promo.Prezzo, promo.PrezzoIvato, promo.PrezzoPromoIvato, promo.IdIvaRC, promo.ValoreIvaRC, promo.DescrizioneIvaRC, promo.OfferteDataInizio, promo.OfferteDataFine" EnableViewState="False">
                                            <SelectParameters>
                                                <asp:ControlParameter Name="ID" ControlID="tbArtID" PropertyName="Text" Type="Int32" />
                                                <asp:ControlParameter Name="TCId" ControlID="tbTCID" PropertyName="Text" Type="Int32" DefaultValue="-1" />
                                                <asp:SessionParameter Name="NListino" SessionField="listino" Type="Int32" />
                                            </SelectParameters>
                                        </asp:SqlDataSource>

                                        <asp:Repeater ID="rPromo" runat="server" DataSourceID="sdsPromo" EnableViewState="false" OnItemDataBound="rPromo_ItemDataBound">
                                            <ItemTemplate>
                                                <div style="display:none;">
                                                    <asp:Label ID="lblQtaMin" runat="server" Text='<%#: Eval("OfferteQntMinima") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblMultipli" runat="server" Text='<%#: Eval("OfferteMultipli") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoPromo" runat="server" Text='<%#: Eval("PrezzoPromo") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoPromoIvato" runat="server" Text='<%#: Eval("PrezzoPromoIvato") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoBase" runat="server" Text='<%#: Eval("Prezzo") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoBaseIvato" runat="server" Text='<%#: Eval("PrezzoIvato") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblInOfferta" runat="server" Text='<%#: Eval("InOfferta") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblDataInizio" runat="server" Text='<%#: Eval("OfferteDataInizio") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblDataFine" runat="server" Text='<%#: Eval("OfferteDataFine") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblidIvaRC" runat="server" Text='<%#: Eval("IdIvaRC") %>' Visible="False"></asp:Label>
                                                    <asp:Label ID="lblValoreIvaRC" runat="server" Text='<%#: Eval("ValoreIvaRC") %>' Visible="False"></asp:Label>
                                                </div>
                                                <div style="<%# iif(Eval("InOfferta")=1,"","display:none;") %>">
                                                    <asp:Label ID="lblOfferta" runat="server" Visible="false" Text="PROMO" CssClass="ks-promo-badge ks-cart-offer-text"></asp:Label>
                                                </div>
                                            </ItemTemplate>
                                        </asp:Repeater>
                                    </td>
                                </tr>
                            </ItemTemplate>
                        </asp:Repeater>

                        <!-- Sezione degli Articoli normali, senza spedizione Gratis -->
                        <asp:Repeater ID="Repeater1" runat="server" DataSourceID="sdsArticoli" OnItemCommand="Repeater1_ItemCommand" OnItemDataBound="CartInventoryItemDataBound">
                            <ItemTemplate>
                                <tr id="CartItemRow" runat="server" class="tf-cart-item"
                                    data-ks-cart-row-id='<%#: Eval("id") %>' data-ks-article-id='<%#: Eval("ArticoliId") %>' data-ks-tcid='<%#: Eval("TCId") %>'>
                                    <td class="tf-cart-item_product">
                                        <asp:HyperLink ID="HyperLink3" runat="server" CssClass="img-box" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("articoliid") & "&TCid=" & Eval("TCId") %>'>
                                            <asp:Image ID="Image2" runat="server" ImageUrl='<%# checkImg(Eval("img1")) %>' AlternateText='<%# Convert.ToString(Eval("Descrizione1")) %>' />
                                        </asp:HyperLink>
                                        <div class="cart-info">
                                            <asp:HyperLink ID="HyperLink5" runat="server" CssClass="cart-title body-md-2 fw-semibold link" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("articoliid") & "&TCid=" & Eval("TCId") %>'>
                                                <span class="ks-cart-title">
                                                    <asp:Label ID="Label2" runat="server" Text='<%#: Eval("MarcheDescrizione") %>' CssClass="ks-brand"></asp:Label>
                                                    <span><%#: Eval("Descrizione1") %></span>
                                                </span>
                                            </asp:HyperLink>

                                            <div class="variant-box" style='<%# If(String.IsNullOrWhiteSpace(Convert.ToString(Eval("taglia")) & Convert.ToString(Eval("colore"))), "display:none;", "") %>'>
                                                <p class="body-text-3">Variante:</p>
                                                <asp:Label ID="tagliecolori" runat="server" CssClass="body-text-3" Text='<%#: Eval("taglia") & " " & Eval("colore") %>'></asp:Label>
                                            </div>

                                            <div class="ks-cart-meta body-text-3 mt-1">
                                                <span>Codice: <asp:Label ID="Label3" runat="server" Text='<%#: Eval("Codice") %>' Font-Bold="true"></asp:Label></span>
                                            </div>
                                            <div class="ks-cart-availability mt-2"><%# AvailabilityDisplayHelper.BuildHtml(Container.DataItem, System.Web.HttpContext.Current) %></div>

                                            <span class="ks-cart-badge-free mt-2" data-ks-free-shipping-badge hidden="hidden">Spedizione gratis</span>

                                            <!-- Hidden / technical fields (used by VB code-behind) -->
                                            <asp:TextBox ID="tbArtID" runat="server" Text='<%#: Eval("ArticoliID") %>' Visible="false"></asp:TextBox>
                                            <asp:TextBox ID="tbTCID" runat="server" Text='<%#: Eval("TCId") %>' Visible="false"></asp:TextBox>
                                            <asp:Label ID="lblIvaReverseCharge" runat="server" Text='<%# stampa_iva_applicata(If(IsDBNull(Eval("DescrizioneEsenzioneIva")), "", Eval("DescrizioneEsenzioneIva")),If(IsDBNull(Eval("DescrizioneIvaRC")), "", Eval("DescrizioneIvaRC"))) %>' Visible="true" Font-Size="7pt"></asp:Label>
                                            <asp:Label ID="lblValoreIva" runat="server" Text='<%#: Eval("Valoreiva") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="lblidIvaRC" runat="server" Text='<%#: Eval("IdIvaRC") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="lblPeso" runat="server" Text='<%#: Eval("PesoRiga") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="lblArrivo" runat="server" Text="" Visible="False"></asp:Label>
                                            <asp:Label ID="lblDispo" runat="server" Text='<%#: Eval("giacenza") %>' Visible="False"></asp:Label>
                                            <asp:Label ID="Label7" runat="server" Text='<%#: Eval("Ean") %>' Visible="false"></asp:Label>
                                            <asp:Label ID="lblImp" runat="server" Text='<%#: Eval("Impegnata")%>' Visible="false"></asp:Label>
                                            <asp:Label ID="lbl" runat="server" Text='<%#: Eval("InOrdine")%>' Visible="false"></asp:Label>
                                            <asp:Image ID="imgDispo" runat="server" Visible="false" />
                                        </div>
                                    </td>

                                    <td data-cart-title="Prezzo unitario" class="tf-cart-item_price">
                                        <span class="ks-cart-mobile-label">Prezzo unitario</span>
                                        <p class="cart-price price-text fw-medium">
                                            <span class="ks-cart-server-value"><asp:Label ID="lblPrezzoIvato" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("PrezzoIvato")) %>'></asp:Label><asp:Label ID="lblPrezzo" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("Prezzo")) %>'></asp:Label></span>
                                            <span data-ks-cart-price-net><%# UiPriceFormatter.FormatStorefrontValue(Eval("Prezzo")) %></span>
                                            <span data-ks-cart-price-gross><%# UiPriceFormatter.FormatStorefrontValue(Eval("PrezzoIvato")) %></span>
                                        </p>
                                    </td>

                                    <td data-cart-title="Q.tà" class="tf-cart-item_quantity">
                                        <span class="ks-cart-mobile-label">Quantità</span>
                                        <div id="qtyWrap" runat="server" class="wg-quantity ks-wg-quantity">
                                            <button type="button" class="btn-quantity btn-decrease" aria-label='<%# CartRowLabelAttr("Diminuisci quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Diminuisci quantità") %>'><i class="icon icon-minus" aria-hidden="true"></i></button>
                                            <asp:TextBox ID="tbQta" runat="server" Text='<%#: Eval("qnt") %>' CssClass="quantity-product" TextMode="SingleLine" MaxLength="4" inputmode="numeric" pattern="[0-9]*" autocomplete="off" aria-label='<%# BuildCartRowLabel("Quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Quantità articolo") %>' />
                                            <button type="button" class="btn-quantity btn-increase" aria-label='<%# CartRowLabelAttr("Aumenta quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Aumenta quantità") %>'><i class="icon icon-plus" aria-hidden="true"></i></button>
                                        </div>
                                        <span class="ks-cart-qty-status" data-ks-cart-qty-status aria-live="polite"></span>
                                        <div class="mt-2">
                                            <asp:Button ID="LB_Aggiorna" CommandName="Aggiorna" runat="server" aria-label='<%# BuildCartRowLabel("Aggiorna quantità di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Aggiorna quantità") %>' CausesValidation="false" UseSubmitBehavior="true" CssClass="link body-text-3 ks-cart-qty-fallback tf-btn btn-gray" Text="Aggiorna" />
                                        </div>
                                        <asp:TextBox ID="tbID" runat="server" Text='<%#: Eval("id") %>' Visible="false" />
                                    </td>

                                    <td data-cart-title="Totale riga" class="tf-cart-item_total">
                                        <span class="ks-cart-mobile-label">Totale riga</span>
                                        <p class="cart-total total-price price-text fw-medium">
                                            <span class="ks-cart-server-value"><asp:Label ID="lblImportoIvato" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("ImportoIvato")) %>'></asp:Label><asp:Label ID="lblImporto" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("Importo")) %>' Visible="false"></asp:Label></span>
                                            <span data-ks-cart-total-net><%# UiPriceFormatter.FormatStorefrontValue(Eval("Importo")) %></span>
                                            <span data-ks-cart-total-gross><%# UiPriceFormatter.FormatStorefrontValue(Eval("ImportoIvato")) %></span>
                                        </p>
                                    </td>

                                    <td data-cart-title="Rimuovi" class="ks-cart-remove-cell text-xxl-end">
                                        <button type="submit" form="ksNativeCartForm" name="ksCartAction" value='<%# BuildRemoveCartActionValue(Eval("id"), "standard") %>'
                                            class="ks-cart-remove-button icon icon-close link border-0 bg-transparent" title='<%# CartRowLabelAttr("Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo") %>' aria-label='<%# CartRowLabelAttr("Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo") %>'><span class="visually-hidden"><%# CartRowLabelText("Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo") %></span></button>
                                    </td>
                                </tr>

                                <tr class="ks-cart-item-promo">
                                    <td colspan="5">
                                        <asp:SqlDataSource ID="sdsPromo" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>" ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
                                            SelectCommand="SELECT promo.ID, promo.TCid, promo.OfferteID, promo.OfferteDettagliId, promo.NListino, promo.Prezzo, promo.PrezzoIvato, promo.PrezzoPromo, promo.PrezzoPromoIvato, promo.OfferteQntMinima, promo.OfferteMultipli, promo.InOfferta, promo.OfferteDataInizio, promo.OfferteDataFine, promo.IdIvaRC, promo.ValoreIvaRC, promo.DescrizioneIvaRC FROM (SELECT DISTINCT ID, COALESCE(TCid,-1) AS TCid, OfferteID, OfferteDettagliId, NListino, Prezzo, PrezzoIvato, PrezzoPromo, PrezzoPromoIvato, OfferteQntMinima, OfferteMultipli, InOfferta, OfferteDataInizio, OfferteDataFine, IdIvaRC, ValoreIvaRC, DescrizioneIvaRC FROM vsuperarticoli WHERE ID=?ID AND NListino=?NListino AND COALESCE(TCid,-1)=?TCId AND COALESCE(InOfferta,0)=1 AND (OfferteDataInizio IS NULL OR OfferteDataInizio&lt;=CURDATE()) AND (OfferteDataFine IS NULL OR OfferteDataFine&gt;=CURDATE())) promo ORDER BY CASE WHEN COALESCE(promo.OfferteMultipli,0)=10 THEN 0 WHEN COALESCE(promo.OfferteQntMinima,0)&gt;0 THEN 1 WHEN COALESCE(promo.OfferteMultipli,0)&gt;0 THEN 2 ELSE 3 END, COALESCE(promo.OfferteMultipli,0) ASC, COALESCE(promo.OfferteQntMinima,0) ASC, promo.PrezzoPromo DESC, promo.OfferteDettagliId, promo.TCid, promo.NListino, promo.OfferteID, promo.ID, promo.Prezzo, promo.PrezzoIvato, promo.PrezzoPromoIvato, promo.IdIvaRC, promo.ValoreIvaRC, promo.DescrizioneIvaRC, promo.OfferteDataInizio, promo.OfferteDataFine" EnableViewState="False">
                                            <SelectParameters>
                                                <asp:ControlParameter Name="ID" ControlID="tbArtID" PropertyName="Text" Type="Int32" />
                                                <asp:ControlParameter Name="TCId" ControlID="tbTCID" PropertyName="Text" Type="Int32" DefaultValue="-1" />
                                                <asp:SessionParameter Name="NListino" SessionField="listino" Type="Int32" />
                                            </SelectParameters>
                                        </asp:SqlDataSource>

                                        <asp:Repeater ID="rPromo" runat="server" DataSourceID="sdsPromo" EnableViewState="false" OnItemDataBound="rPromo_ItemDataBound">
                                            <ItemTemplate>
                                                <div style="display:none;">
                                                    <asp:Label ID="lblQtaMin" runat="server" Text='<%#: Eval("OfferteQntMinima") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblMultipli" runat="server" Text='<%#: Eval("OfferteMultipli") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoPromo" runat="server" Text='<%#: Eval("PrezzoPromo") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoPromoIvato" runat="server" Text='<%#: Eval("PrezzoPromoIvato") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoBase" runat="server" Text='<%#: Eval("Prezzo") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblPrezzoBaseIvato" runat="server" Text='<%#: Eval("PrezzoIvato") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblInOfferta" runat="server" Text='<%#: Eval("InOfferta") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblDataInizio" runat="server" Text='<%#: Eval("OfferteDataInizio") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblDataFine" runat="server" Text='<%#: Eval("OfferteDataFine") %>' Visible="false"></asp:Label>
                                                    <asp:Label ID="lblidIvaRC" runat="server" Text='<%#: Eval("IdIvaRC") %>' Visible="False"></asp:Label>
                                                    <asp:Label ID="lblValoreIvaRC" runat="server" Text='<%#: Eval("ValoreIvaRC") %>' Visible="False"></asp:Label>
                                                </div>
                                                <div style="<%# iif(Eval("InOfferta")=1,"","display:none;") %>">
                                                    <asp:Label ID="lblOfferta" runat="server" Visible="false" Text="PROMO" CssClass="ks-promo-badge ks-cart-offer-text"></asp:Label>
                                                </div>
                                            </ItemTemplate>
                                        </asp:Repeater>
                                    </td>
                                </tr>
                            </ItemTemplate>
                        </asp:Repeater>

                    </tbody>
                        </table>
                    </div>
                    </div>
                </div>
            </div>

            <asp:Panel ID="CartReadUnavailablePanel" runat="server" CssClass="ks-alert ks-alert-warning" Visible="false" role="alert" aria-live="assertive">
                <h4>Il carrello non è al momento consultabile</h4>
                <p>Non possiamo verificare gli articoli in questo momento. Questo messaggio non indica che il carrello sia vuoto.</p>
                <a href="carrello.aspx" class="tf-btn btn-gray">Ricarica il carrello</a>
            </asp:Panel>

            <asp:Panel ID="CartEmptyPanel" runat="server" CssClass="ks-cart-empty ks-cart-empty-card" Visible="false">
                <div class="ks-cart-message-icon">
                    <i class="icon-shop-cart-1"></i>
                </div>
                <div class="ks-cart-message-content">
                    <h1>Il carrello è vuoto</h1>
                    <p class="body-text-3">Aggiungi prodotti dal catalogo e torna qui quando vuoi completare l'acquisto.</p>
                    <div class="box-btn ks-cart-message-actions">
                        <a href="articoli.aspx" class="tf-btn ks-cart-empty-primary">Sfoglia il catalogo</a>
                        <a href="Default.aspx" class="tf-btn ks-cart-empty-secondary">Torna alla home</a>
                    </div>
                </div>
            </asp:Panel>

            <div id="Qnt_Errata" runat="server" class="ks-alert ks-alert-danger" visible="false">
                La quantità di un articolo non è valida.<br />Inserisci una quantità intera da 1 a 9999 oppure rimuovi l'articolo dal carrello.
            </div>

            <asp:Panel ID="pnlLoginRequired" runat="server" ClientIDMode="Static" Visible="false">
                <%-- CART-LOGIN-FOCUS-1A: il segnalibro e il riquadro stesso e puo ricevere il fuoco: con uno span vuoto il browser, arrivando sul segnalibro, toglieva il fuoco dato dallo script. --%>
                <div id="ksCartLoginRequired" class="ks-cart-message ks-cart-message-login" tabindex="-1" role="group" aria-labelledby="ksCartLoginRequiredTitle">
                <div class="ks-cart-message-icon">
                    <i class="icon-user"></i>
                </div>
                <div class="ks-cart-message-content">
                    <h4 id="ksCartLoginRequiredTitle">Accedi per inviare l'ordine</h4>
                    <p class="body-text-3">Per completare l'ordine devi accedere o registrarti. Il tuo carrello è ancora qui.</p>
                    <a id="ksCartLoginRequiredLink" href="login.aspx?ReturnUrl=%2Fcarrello.aspx" class="tf-btn">Accedi o registrati</a>
                </div>
                </div>
            </asp:Panel>
            </div>

            <!-- Buono Sconto (dati) -->
            <div id="CartActionsWrap" runat="server" class="ks-cart-support-panel">
            <asp:SqlDataSource ID="SqlDataBuonoSconto" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
                EnableViewState="False" ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
                SelectCommand="SELECT * FROM buoni_sconti WHERE id=@idBuonoSconto">
                <SelectParameters>
                    <asp:SessionParameter DefaultValue="0" Name="idBuonoSconto" SessionField="BuonoSconto_id" Type="Int32" />
                </SelectParameters>
            </asp:SqlDataSource>

            <div class="cart-bottom ks-cart-bottom ks-cart-layout">
                <div class="col-12 col-lg-8 ks-cart-main">
                    <asp:Panel ID="Panel_BuoniSconto" runat="server" HorizontalAlign="left" CssClass="ip-discount-code ks-coupon-panel ks-cart-discount-panel">
                        <div class="ks-coupon-title body-md-2 fw-semibold">Hai un codice sconto?</div>
                        <div class="ks-coupon-copy body-text-3">Inseriscilo qui prima di procedere.</div>
                        <asp:GridView ID="GV_BuoniSconti" DataSourceID="SqlDataBuonoSconto" runat="server" AutoGenerateColumns="False" GridLines="None" BorderStyle="None" CellSpacing="0" ShowHeader="False" Width="100%" CssClass="ks-applied-coupon-grid">
                            <Columns>
                                <asp:TemplateField>
                                    <ItemTemplate>
                                        <asp:Label ID="lbl_idBuonoSconto" runat="server" Text='<%#: Eval("id")%>' Visible="false"></asp:Label>
                                        <asp:Label ID="lbl_Percentuale_BuonoSconto" runat="server" Text='<%#: Eval("scontoPercentuale")%>' Visible="false"></asp:Label>
                                        <asp:Label ID="lbl_scontoFisso_BuonoSconto" runat="server" Text='<%#: Eval("scontoFisso")%>' Visible="false"></asp:Label>
                                        <asp:Label ID="lbl_valore_BuonoSconto" runat="server" Text='<%#: Eval("valore")%>' Visible="false"></asp:Label>
                                        <asp:Label ID="lbl_ScontoVettore" runat="server" Text='<%#: Eval("scontoVettore")%>' Visible="false"></asp:Label>

                                        <div class="ks-discount-card mb-3">
                                            <div class="ks-discount-card__header">Buono sconto applicato</div>
                                            <div class="ks-discount-card__body">
                                                <div>
                                                    <div class="body-md-2 fw-semibold">
                                                        <asp:Label ID="lbl_Descrizione1_BuonoSconto" runat="server" Text='<%#: Eval("descrizione1")%>'></asp:Label>
                                                    </div>
                                                    <div class="body-text-3">
                                                        <asp:Label ID="lbl_Descrizione2_BuonoSconto" runat="server" Text='<%#: Eval("descrizione2")%>'></asp:Label>
                                                    </div>
                                                </div>
                                                <div class="ks-discount-card__value">
                                                    <asp:Label ID="lbl_TotSconto" runat="server" Text=""></asp:Label>
                                                </div>
                                            </div>
                                            <div class="ks-discount-card__footer">
                                                <asp:LinkButton ID="CancellaBuonoSconto" CommandName="CancellaBuonoSconto" runat="server" CssClass="link ks-discount-legacy-cancel">Elimina buono sconto</asp:LinkButton>
                                            </div>
                                        </div>
                                    </ItemTemplate>
                                </asp:TemplateField>
                            </Columns>
                        </asp:GridView>
                        <div class="ks-coupon-controls">
                            <asp:TextBox ID="TB_BuonoSconto" runat="server" CssClass="form-control ks-coupon-input" placeholder="Inserisci codice sconto"></asp:TextBox>
                            <asp:Button ID="BT_ApplicaBuonoSconto" runat="server" CausesValidation="false" Text="Applica" CssClass="tf-btn btn-gray ks-coupon-apply" />
                        </div>
                        <div class="ks-coupon-feedback body-text-3">
                            <asp:Image ID="checkOKBuonoSconto" runat="server" ImageUrl="/Public/assets/images/ico/modalok.svg" Height="30px" Visible="false" />
                            <asp:Image ID="checkNOBuonoSconto" runat="server" ImageUrl="/Public/assets/images/ico/modalno.svg" Height="30px" Visible="false" />
                            <asp:Label ID="lblBuonoScontoConvalida" runat="server" Text=""></asp:Label>
                            <asp:LinkButton ID="LB_CancelBuonoSconto" runat="server" CssClass="link" ForeColor="Red" Visible="false">Elimina codice</asp:LinkButton>
                        </div>
                    </asp:Panel>

                    <!-- Hidden technical fields used by VB -->
                    <asp:TextBox ID="tbVettoriId" runat="server" ToolTip="VettoriId" Style="display:none" Width="20px"></asp:TextBox>
                    <asp:TextBox ID="tbPagamenti" runat="server" ToolTip="PagamentiId" Style="display:none" Width="20px"></asp:TextBox>
                    <asp:TextBox ID="tbShopIdGestPay" runat="server" ToolTip="tShopIdGestPay" Style="display:none" Width="20px"></asp:TextBox>
                    <asp:TextBox ID="tbContrPerc" runat="server" ToolTip="Contrassegno Percentuale" Style="display:none" Width="20px"></asp:TextBox>
                    <asp:TextBox ID="tbContrFisso" runat="server" ToolTip="Contrassegno Fisso" Style="display:none" Width="20px"></asp:TextBox>
                    <asp:TextBox ID="tbContrMinimo" runat="server" ToolTip="Contrassegno Minimo" Style="display:none" Width="20px"></asp:TextBox>
                    <asp:TextBox ID="tbPeso" runat="server" Width="20px" Style="display:none" ToolTip="Peso"></asp:TextBox>
                    <asp:TextBox ID="tbTotale" runat="server" Width="20px" Style="display:none" ToolTip="Totale"></asp:TextBox>
                </div>

                <div id="CartSummaryColumn" runat="server" class="col-12 col-lg-4 ks-cart-side">
                    <div class="tf-page-cart-footer">
                        <div class="tf-cart-summery ks-summary-card">
                            <h4 class="title">Riepilogo carrello</h4>
                            <div class="ks-cart-subtotal-card">
                                <span class="ks-info-label">Totale articoli</span>
                                <strong><asp:Label ID="lblCartSubtotalOnly" runat="server" Text="0,00" CssClass="ks-cart-subtotal-value" data-ks-cart-subtotal="true"></asp:Label></strong>
                                <p class="body-text-3">Consegna e costi del pagamento vengono indicati nel prossimo passaggio, prima di inviare l'ordine.</p>
                            </div>
                        <table width="100%" id="TableConteggi" runat="server" visible="false" class="ks-summary-table">
                            <tr>
                                <td align="right">Imponibile:</td>
                                <td align="right"><asp:Label ID="lblImponibile" runat="server" Text="0,00" Font-Bold="true"></asp:Label></td>
                            </tr>
                            <tr>
                                <td align="right">Spedizione:</td>
                                <td align="right"><asp:Label ID="lblSpeseSped" runat="server" Text="0,00" Font-Bold="true"></asp:Label></td>
                            </tr>
                            <tr>
                                <td align="right">Assicurazione:</td>
                                <td align="right"><asp:Label ID="lblSpeseAss" runat="server" Text="0,00" Font-Bold="true"></asp:Label></td>
                            </tr>
                            <tr>
                                <td align="right">IVA:</td>
                                <td align="right"><asp:Label ID="lblIva" runat="server" Text="0,00" Font-Bold="true"></asp:Label></td>
                            </tr>
                            <tr>
                                <td align="right">Pagamento:</td>
                                <td align="right"><asp:Label ID="lblPagamento" runat="server" Text="0,00" Font-Bold="true"></asp:Label></td>
                            </tr>
                            <tr>
                                <td align="right">Buono Sconto:</td>
                                <td align="right"><asp:Label ID="lblBuonoSconto" runat="server" Text="0,00" Font-Bold="true"></asp:Label></td>
                            </tr>
                            <tr>
                                <td align="right">Buono Sconto IVA:</td>
                                <td align="right"><asp:Label ID="lblBuonoScontoIVA" runat="server" Text="0,00" Font-Bold="true"></asp:Label></td>
                            </tr>
                            <tr class="ks-summary-total-row">
                                <td align="right"><b>Totale:</b></td>
                                <td align="right"><asp:Label ID="lblTotale" runat="server" Text="0,00" Font-Bold="true" CssClass="ks-total" ></asp:Label></td>
                            </tr>
                        </table>
                        <div class="ks-cart-trust-list">
                            <div class="ks-cart-trust-item">
                                <i class="icon-shield"></i>
                                <span>Pagamento sicuro nello step finale.</span>
                            </div>
                            <div class="ks-cart-trust-item">
                                <i class="icon-shop-cart-2"></i>
                                <span>Potrai ricontrollare spedizione, pagamento e note prima della conferma.</span>
                            </div>
                        </div>
                        </div>
                    </div>
                </div>
            </div>

            <div ID="canorder" runat="server" class="ks-cart-message ks-cart-message-warning">
                <div class="ks-cart-message-icon">
                    <i class="icon-info"></i>
                </div>
                <div class="ks-cart-message-content">
                    <h4>Ordine non disponibile per il tuo profilo</h4>
                    <p class="body-text-3">Non sei un utente abilitato a procedere con l'ordine. Contattaci se desideri procedere comunque.</p>
                </div>
            </div>

            <div class="box-btn ks-cart-buttons ks-cart-actions">
                <div class="ks-right">
                    <asp:Button ID="btCompleta" runat="server" CssClass="tf-btn" CausesValidation="false" Text="Continua con spedizione e pagamento" />
                    <span class="ks-cart-checkout-wait" data-ks-cart-checkout-wait role="status" hidden="hidden">Attendi il salvataggio della quantità.</span>
                </div>
                <asp:Button ID="btContinua" runat="server" CssClass="tf-btn btn-gray" CausesValidation="false" UseSubmitBehavior="true" Text="Continua lo Shopping" />
                <asp:Button ID="btAggiorna" runat="server" CssClass="tf-btn btn-gray ks-cart-qty-fallback" CausesValidation="false" UseSubmitBehavior="true" Text="Aggiorna Carrello" />
                <asp:Panel ID="btSvuota" runat="server" style="display:contents">
                    <asp:Literal ID="litClearCartAction" runat="server" />
                </asp:Panel>
            </div>
            </div>
            </div>
            <%-- SITE-BANNER-CART-1A: messaggio di servizio (posizione 6), fuori dalla griglia a due colonne; lo decide BindCartBanner. --%>
            <asp:PlaceHolder ID="phCartBanner" runat="server" Visible="false" EnableViewState="false"><asp:Literal ID="litCartBanner" runat="server" Mode="PassThrough" EnableViewState="false" /></asp:PlaceHolder>
        </div>
    </section>

<asp:Panel ID="Panel_Unico" runat="server" CssClass="ks-checkout-panel">   
    
    <% If tOrdine IsNot Nothing AndAlso tOrdine.Visible Then %>
    <section class="tf-page-checkout flat-spacing-11 ks-cart-page ks-cart-modern ks-checkout-shell ks-checkout-modern <%= If(IsCheckoutConfirmStep(), "ks-cart-step-confirm", "ks-cart-step-checkout") %>">
        <div class="container">
            <div class="tf-checkout-wrap flex-lg-nowrap">
                <div class="page-checkout">
    <% End If %>
<asp:Panel ID="tOrdine" runat="server" Visible="false" CssClass="ks-checkout">
    <asp:Panel ID="PnlSpedizione" runat="server" Width="100%" Visible="true" style="overflow:hidden;"  CssClass="wrap ks-checkout-section ks-delivery-address-section">
                            <h5 class="title fw-semibold"><i class="icon-location" aria-hidden="true"></i> Dove consegniamo</h5>
        <div class="ks-address-header">
            <asp:Label ID="lblAddressSelectionBadge" runat="server" CssClass="ks-address-status-badge" EnableViewState="false" />
            <p class="body-text-3 text-main-2 ks-section-help">Scegli dove consegnare questo ordine. Puoi verificare tutti i dati prima della conferma.</p>
        </div>
        <div class="ks-address-picker-card">
            <div class="ks-address-picker-copy">
                <asp:Label ID="lblAddressSelectionHint" runat="server" CssClass="body-md-2 fw-semibold" EnableViewState="false" />
                <span class="body-text-3 text-main-2">Controlla CAP, citt&agrave; e provincia per evitare ritardi nella consegna.</span>
            </div>
            <div class="ks-address-picker-control">
                <asp:Label ID="lblChooseShippingAddress" runat="server" AssociatedControlID="LstScegliIndirizzo" CssClass="body-text-3 fw-semibold" Text="Cambia indirizzo" />
                    <asp:DropDownList ID="LstScegliIndirizzo" runat="server" CssClass="form-select ks-form-select" AutoPostBack="true" OnSelectedIndexChanged="LstScegliIndirizzo_SelectedIndexChanged" />
                    <asp:Label ID="lblAddressSelectionMessage" runat="server" CssClass="body-text-3 text-main-2 d-block mt-2" EnableViewState="false" />
                    <asp:Label ID="lblAddressSelectionInlineStatus" runat="server" CssClass="ks-address-inline-status" EnableViewState="false" />
            </div>
        </div>
        <div class="ks-info-card-grid ks-address-summary">
            <div class="ks-info-card ks-info-card-wide">
                <span class="ks-info-label">Destinatario</span>
                <strong><asp:Label ID="lblTab_RagioneSocialeSpedizione" runat="server" /></strong>
                <span><asp:Label ID="lblTab_NomeSpedizione" runat="server" /></span>
            </div>
            <div class="ks-info-card ks-info-card-wide">
                <span class="ks-info-label">Indirizzo</span>
                <strong><asp:Label ID="lblTab_IndirizzoSpedizione" runat="server" /></strong>
                <span><asp:Label ID="lblTab_CapSpedizione" runat="server" /> <asp:Label ID="lblTab_CittaSpedizione" runat="server" /> (<asp:Label ID="lblTab_ProvinciaSpedizione" runat="server" />)</span>
            </div>
            <div class="ks-info-card">
                <span class="ks-info-label">Zona</span>
                <strong><asp:Label ID="lblTab_ZonaSpedizione" runat="server" /></strong>
            </div>
            <div class="ks-info-card">
                <span class="ks-info-label">Telefono</span>
                <strong><asp:Label ID="lblTab_TelSpedizione" runat="server" /></strong>
            </div>
            <div class="ks-info-card ks-info-card-wide">
                <span class="ks-info-label">Note destinazione</span>
                <strong><asp:Label ID="lblTab_NotaDestinazione" runat="server" /></strong>
            </div>
        </div>
        <div class="ks-address-smart-notes">
            <div class="ks-address-smart-note">
                <i class="icon-delivery-2"></i>
                <asp:Label ID="lblAddressQualityHint" runat="server" EnableViewState="false" />
            </div>
        </div>
        <div class="ks-address-actions">
            <asp:LinkButton ID="btnCartAddressAdd" runat="server" CssClass="tf-btn" CausesValidation="false" OnClick="btnCartAddressAdd_Click">Aggiungi nuovo indirizzo</asp:LinkButton>
            <asp:LinkButton ID="btnCartAddressEdit" runat="server" CssClass="tf-btn btn-gray" CausesValidation="false" OnClick="btnCartAddressEdit_Click">Modifica indirizzo selezionato</asp:LinkButton>
            <div id="open1" runat="server"><a href="/my-account-address.aspx" class="tf-btn btn-line" rel="nofollow">Gestisci tutti gli indirizzi</a></div>
        </div>
        <asp:Panel ID="pnlCartAddressEditor" runat="server" Visible="false" CssClass="ks-cart-address-editor">
            <asp:HiddenField ID="hfCartAddressMode" runat="server" Value="add" />
            <asp:HiddenField ID="hfCartAddressId" runat="server" Value="0" />
            <div class="ks-cart-address-editor-head">
                <div>
                    <asp:Literal ID="litCartAddressEditorTitle" runat="server" />
                    <p class="body-text-3 text-main-2">Compila solo i dati utili alla spedizione. I controlli sono locali e nessun dato viene inviato a servizi esterni.</p>
                </div>
                <asp:Label ID="lblCartAddressEditorHint" runat="server" CssClass="ks-address-inline-status" EnableViewState="false" />
            </div>
            <asp:Label ID="lblCartAddressEditorMessage" runat="server" CssClass="ks-address-form-message" EnableViewState="false" />
            <div class="ks-cart-address-form-grid">
                <div class="ks-form-field">
                    <label for="<%= tbCartRagioneSocialeA.ClientID %>">Ragione sociale / Cognome</label>
                    <asp:TextBox ID="tbCartRagioneSocialeA" runat="server" CssClass="form-control ks-form-control" MaxLength="100" />
                </div>
                <div class="ks-form-field">
                    <label for="<%= tbCartNomeA.ClientID %>">Nome</label>
                    <asp:TextBox ID="tbCartNomeA" runat="server" CssClass="form-control ks-form-control" MaxLength="50" />
                </div>
                <div class="ks-form-field ks-form-field-wide">
                    <label for="<%= tbCartIndirizzoA.ClientID %>">Indirizzo *</label>
                    <asp:TextBox ID="tbCartIndirizzoA" runat="server" CssClass="form-control ks-form-control" MaxLength="100" />
                </div>
                <div class="ks-form-field">
                    <label for="<%= tbCartCapA.ClientID %>">CAP</label>
                    <asp:TextBox ID="tbCartCapA" runat="server" CssClass="form-control ks-form-control" MaxLength="5" AutoPostBack="true" OnTextChanged="tbCartCapA_TextChanged" />
                </div>
                <div class="ks-form-field">
                    <label id="ksCartCityLabel" for="<%= tbCartCittaA.ClientID %>">Citta *</label>
                    <asp:TextBox ID="tbCartCittaA" runat="server" CssClass="form-control ks-form-control" MaxLength="80" ReadOnly="true" />
                    <asp:DropDownList ID="ddlCartCittaA" runat="server" CssClass="form-select ks-form-select ks-cart-city-select" Visible="false" AutoPostBack="true" OnSelectedIndexChanged="ddlCartCittaA_SelectedIndexChanged" aria-labelledby="ksCartCityLabel" />
                </div>
                <div class="ks-form-field">
                    <label for="<%= tbCartProvinciaA.ClientID %>">Provincia</label>
                    <asp:TextBox ID="tbCartProvinciaA" runat="server" CssClass="form-control ks-form-control" MaxLength="10" ReadOnly="true" />
                </div>
                <asp:HiddenField ID="hfCartResolvedCap" runat="server" />
                <asp:HiddenField ID="hfCartResolvedCity" runat="server" />
                <asp:HiddenField ID="hfCartResolvedProvince" runat="server" />
                <div class="ks-form-field">
                    <label for="<%= tbCartZona.ClientID %>">Zona</label>
                    <asp:TextBox ID="tbCartZona" runat="server" CssClass="form-control ks-form-control" MaxLength="100" />
                </div>
                <div class="ks-form-field">
                    <label for="<%= tbCartTelefonoA.ClientID %>">Telefono</label>
                    <asp:TextBox ID="tbCartTelefonoA" runat="server" CssClass="form-control ks-form-control" MaxLength="30" />
                </div>
                <div class="ks-form-field">
                    <label for="<%= tbCartCellulareA.ClientID %>">Cellulare</label>
                    <asp:TextBox ID="tbCartCellulareA" runat="server" CssClass="form-control ks-form-control" MaxLength="30" />
                </div>
                <div class="ks-form-field">
                    <label for="<%= tbCartFaxA.ClientID %>">Fax</label>
                    <asp:TextBox ID="tbCartFaxA" runat="server" CssClass="form-control ks-form-control" MaxLength="30" />
                </div>
                <div class="ks-form-field">
                    <label for="<%= tbCartNazioneA.ClientID %>">Nazione</label>
                    <asp:TextBox ID="tbCartNazioneA" runat="server" CssClass="form-control ks-form-control" MaxLength="50" />
                </div>
                <div class="ks-form-field ks-form-field-wide">
                    <label for="<%= tbCartNote.ClientID %>">Note per la consegna</label>
                    <asp:TextBox ID="tbCartNote" runat="server" CssClass="form-control ks-form-control" MaxLength="255" TextMode="MultiLine" Rows="3" />
                </div>
            </div>
            <div class="ks-cart-address-options">
                <label><asp:CheckBox ID="chkCartAddressUseForOrder" runat="server" Checked="true" /> Usa questo indirizzo per l'ordine corrente</label>
                <label><asp:CheckBox ID="chkCartAddressSetDefault" runat="server" /> Imposta come predefinito</label>
            </div>
            <div class="ks-address-actions">
                <asp:Button ID="btnCartAddressSave" runat="server" CssClass="tf-btn" Text="Salva indirizzo" CausesValidation="false" OnClick="btnCartAddressSave_Click" />
                <asp:Button ID="btnCartAddressCancel" runat="server" CssClass="tf-btn btn-gray" Text="Annulla" CausesValidation="false" OnClick="btnCartAddressCancel_Click" />
            </div>
        </asp:Panel>
        </asp:Panel>
    <div id="promo_vettori">
    <asp:Panel ID="pSpedizione" runat="server" Width="100%" Visible="true" style="overflow:hidden;" CssClass="wrap ks-checkout-section ks-shipping-section">
                <h5 id="ksShippingTitle" class="title fw-semibold"><i class="icon-delivery-2" aria-hidden="true"></i> Scegli la consegna</h5>
                <p class="body-text-3 text-main-2 ks-section-help">Seleziona una delle opzioni disponibili. Il riepilogo si aggiorna con le spese di consegna.</p>
                <asp:Panel ID="phFreeShippingGoal" runat="server" Visible="false" CssClass="ks-cart-quantity-commercial-notice ks-free-shipping-goal" role="status" aria-live="polite">
                    <i class="icon-delivery-2" aria-hidden="true"></i>
                    <div>
                        <strong class="ks-free-shipping-goal-title">Il tuo obiettivo: spedizione gratuita</strong>
                        <p><asp:Literal ID="litFreeShippingGoal" runat="server" /></p>
                        <p class="ks-free-shipping-goal-note">La soglia riguarda gli articoli idonei e il limite di peso della promozione.</p>
                    </div>
                </asp:Panel>
                <div class="ks-delivery-choices" role="group" aria-labelledby="ksShippingTitle">
<!--<div id="infobar" style="width:100%; color:White; font-weight:bold; height:50px; background-image:url('Public/Images/StepCarrello1.png'); background-size:100%; background-repeat:no-repeat;"></div>-->
<asp:GridView ID="gvVettoriPromo" runat="server"
        AutoGenerateColumns="False" CellPadding="1" DataSourceID="sdsVettoriPromo"
        GridLines="None" Width="100%" DataKeyNames="id,AssicurazionePercentuale,AssicurazioneMinimo,ContrassegnoPercentuale,ContrassegnoFisso,ContrassegnoMinimo" CssClass="ks-checkout-grid ks-option-list ks-promo-options">
            <Columns>
                <asp:TemplateField ShowHeader="False">
                    <ItemTemplate>
                        <ccwc:RadioButton ID="rbSpedizione" runat="server" AutoPostBack="True" Checked='false'
                            GroupName="spedizione" Value='<%#: Eval("Id") %>' aria-label='<%# Eval("Descrizione") %>' />
                    </ItemTemplate>
                    <ItemStyle CssClass="ks-option-select" HorizontalAlign="Left" VerticalAlign="Middle" />
                </asp:TemplateField>
                <asp:TemplateField InsertVisible="False" SortExpression="id" Visible="False" ShowHeader="False">
                    <EditItemTemplate>
                        <asp:Label ID="Label1" runat="server" Text='<%#: Eval("id") %>'></asp:Label>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblId" runat="server" Text='<%# Bind("id") %>'></asp:Label>
                    </ItemTemplate>
                    <ItemStyle HorizontalAlign="Left" VerticalAlign="Middle" />
                </asp:TemplateField>
                <asp:TemplateField InsertVisible="False" ShowHeader="False" Visible="False">
                     <ItemTemplate>
                        <img src='<%# "Public/Vettori/" & Eval("Img") %>' title='PROMO fino al <%#: Eval("Promo_Data_Fine","{0:dd/MM/yyyy}") %>' alt="" />
                    </ItemTemplate>
                    <ItemStyle HorizontalAlign="Left" VerticalAlign="Middle" />
                </asp:TemplateField>
                <asp:TemplateField SortExpression="Descrizione" ShowHeader="False">
                    <ItemTemplate>
                        <label class="ks-option-name" for='<%# CType(Container, System.Web.UI.Control).FindControl("rbSpedizione").ClientID %>'><%#: Eval("Descrizione") %></label>
                        <span class="ks-option-badge">Tariffa promozionale</span>
                        <div class="ks-option-conditions">
                            <span>Soglia IVA inclusa: <strong><%# FormatManagedPromoThreshold(Eval("CostoMinimo")) %></strong></span>
                            <span>Peso massimo: <strong><%#: Eval("PesoMax", "{0:0.#} kg") %></strong></span>
                        </div>
                        <span class="ks-option-detail"><%#: mancano_ancora(Eval("CostoMinimo"), Eval("CostoFisso"), Eval("Costo_Percentuale"), Eval("PesoMax")) %></span>
                    </ItemTemplate>
                    <ItemStyle CssClass="ks-option-copy" HorizontalAlign="Left" VerticalAlign="Middle" />
                </asp:TemplateField>
                <asp:TemplateField SortExpression="AssicurazionePercentuale" ShowHeader="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox1" runat="server" Text='<%# Bind("AssicurazionePercentuale") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblAssPerc" runat="server" Text='<%# Bind("AssicurazionePercentuale", "{0:F}") %>'
                            Visible="False"></asp:Label>
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" />
                </asp:TemplateField>
                <asp:TemplateField SortExpression="AssicurazioneMinimo" Visible="False" ShowHeader="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox4" runat="server" Text='<%# Bind("AssicurazioneMinimo") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblAssicurazioneMinimo" runat="server" Text='<%# Bind("AssicurazioneMinimo") %>'></asp:Label>
                    </ItemTemplate>
                </asp:TemplateField>
                <asp:TemplateField SortExpression="ContrassegnoPercentuale" Visible="False" ShowHeader="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox2" runat="server" Text='<%# Bind("ContrassegnoPercentuale") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblContrPerc" runat="server" Text='<%# Bind("ContrassegnoPercentuale", "{0:F}") %>'></asp:Label>
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" />
                </asp:TemplateField>
                <asp:TemplateField SortExpression="ContrassegnoFisso" Visible="False" ShowHeader="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox3" runat="server" Text='<%# Bind("ContrassegnoFisso") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblContrFisso" runat="server" Text='<%# Bind("ContrassegnoFisso", "{0:F}") %>'></asp:Label>
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" />
                </asp:TemplateField>
                <asp:TemplateField SortExpression="ContrassegnoMinimo" Visible="False" ShowHeader="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox5" runat="server" Text='<%# Bind("ContrassegnoMinimo") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblContrMinimo" runat="server" Text='<%# Bind("ContrassegnoMinimo") %>'></asp:Label>
                    </ItemTemplate>
                </asp:TemplateField>
                <asp:BoundField DataField="PesoMax"
                 SortExpression="PesoMax" DataFormatString="{0:F}" Visible="False" ShowHeader="False">
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" VerticalAlign="Middle" />
                </asp:BoundField>
                <asp:TemplateField HeaderText="Costo">
                    <ItemTemplate>
                    <% If (Me.Session("IvaTipo") = 1) Then%>
                        <asp:Label ID="lblCosto" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("CostoFisso")) %>'></asp:Label>
                    <%Else%>
                        <asp:Label ID="Label10" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue((Convert.ToDecimal(Eval("CostoFisso"), System.Globalization.CultureInfo.InvariantCulture)*((Convert.ToDecimal(Session("Iva_Vettori"), System.Globalization.CultureInfo.InvariantCulture)/100D)+1D))) %>'></asp:Label>
                    <%End If%>
                    </ItemTemplate>
                    <ItemStyle CssClass="ks-option-price" Wrap="False" HorizontalAlign="Right" VerticalAlign="Middle" />
                    <HeaderStyle HorizontalAlign="Right" VerticalAlign="Middle" />
                </asp:TemplateField>
                <asp:TemplateField Visible="False">
                    <ItemTemplate>
                        Soglia:<asp:Label ID="lblSogliaMinima" runat="server" Text='<%#: Eval("Soglia_Minima") %>'></asp:Label><br />
                        Peso Max:<asp:Label ID="lblPeso" runat="server" Text='<%#: Eval("PesoMax") %>'></asp:Label><br />
                        Percentuale:<asp:Label ID="lblPercentuale" runat="server" Text='<%#: Eval("Costo_Percentuale") %>'></asp:Label>
                    </ItemTemplate>
                </asp:TemplateField>
                <asp:TemplateField HeaderText="Soglia tariffa promo (IVA incl)" Visible="False">
                    <ItemTemplate>
                        <asp:Label ID="Label2" runat="server" Text='<%# FormatManagedPromoThreshold(Eval("CostoMinimo")) %>'></asp:Label>
                        <img src="Public/Images/interrogativo.png" alt="" title="<%#: mancano_ancora(Eval("CostoMinimo"), Eval("CostoFisso"), Eval("Costo_Percentuale"), Eval("PesoMax")) %>" />
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" VerticalAlign="Middle" Wrap="True" />
                    <ItemStyle HorizontalAlign="Right" VerticalAlign="Middle" Width="130px" Wrap="False" Font-Size="7pt" />
                </asp:TemplateField>
                <asp:BoundField DataField="PesoMax" DataFormatString="{0:0.0} Kg" HeaderText="Peso Massimo" Visible="False">
                    <HeaderStyle HorizontalAlign="Right" VerticalAlign="Middle" />
                    <ItemStyle HorizontalAlign="Right" VerticalAlign="Middle" Width="130px" Wrap="False" Font-Size="7pt" />
                </asp:BoundField>
            </Columns>
            <SelectedRowStyle BackColor="#FFFFC0" />
            <HeaderStyle CssClass="ks-option-header" />
            <AlternatingRowStyle BackColor="WhiteSmoke" BorderStyle="None" />
        </asp:GridView>
        <div id="gvVettori_tooltip">
        <asp:GridView ID="gvVettori" runat="server" AutoGenerateColumns="False" CellPadding="1" DataSourceID="sdsVettori" GridLines="None" Width="100%" DataKeyNames="id,AssicurazionePercentuale,AssicurazioneMinimo,ContrassegnoPercentuale,ContrassegnoFisso,ContrassegnoMinimo" ShowHeader="False" CssClass="ks-checkout-grid ks-option-list">
            <HeaderStyle Font-Bold="False" Font-Size="8pt" HorizontalAlign="Left" ForeColor="#2050AF" />
            <AlternatingRowStyle BackColor="WhiteSmoke" BorderStyle="None" />
            <Columns>
                <asp:TemplateField HeaderText="Seleziona">
                    <ItemTemplate>
                        <ccwc:radiobutton id="rbSpedizione" runat="server" autopostback="True" checked='false'
                            groupname="spedizione" value='<%#: Eval("Id") %>' aria-label='<%# Eval("Descrizione") %>'></ccwc:radiobutton>
                    </ItemTemplate>
                    <ItemStyle CssClass="ks-option-select" />
                </asp:TemplateField>
                <asp:TemplateField HeaderText="id" InsertVisible="False" SortExpression="id" Visible="False">
                    <EditItemTemplate>
                        <asp:Label ID="Label1" runat="server" Text='<%#: Eval("id") %>'></asp:Label>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblId" runat="server" Text='<%# Bind("id") %>'></asp:Label>
                    </ItemTemplate>
                </asp:TemplateField>
                <asp:TemplateField InsertVisible="False" ShowHeader="False" Visible="False">
                     <ItemTemplate>
                        <img class="ml-2" src='<%# "Public/Vettori/" & Eval("Img") %>' title='<%#: Eval("Informazioni") %>' alt="" />
                    </ItemTemplate>
                </asp:TemplateField>
                <asp:TemplateField HeaderText="Descrizione" SortExpression="Descrizione">
                    <ItemTemplate>
                        <label class="ks-option-name" for='<%# CType(Container, System.Web.UI.Control).FindControl("rbSpedizione").ClientID %>'><%#: Eval("Descrizione") %></label>
                        <span class="ks-option-detail"><%#: Eval("Informazioni") %></span>
                    </ItemTemplate>
                    <ItemStyle CssClass="ks-option-copy" />
                </asp:TemplateField>
                <asp:TemplateField HeaderText="Ass.P" SortExpression="AssicurazionePercentuale">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox1" runat="server" Text='<%# Bind("AssicurazionePercentuale") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblAssPerc" runat="server" Text='<%# Bind("AssicurazionePercentuale", "{0:F}") %>'
                            Visible="False"></asp:Label>
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" />
                </asp:TemplateField>
                <asp:TemplateField HeaderText="Ass.M" SortExpression="AssicurazioneMinimo" Visible="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox4" runat="server" Text='<%# Bind("AssicurazioneMinimo") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblAssicurazioneMinimo" runat="server" Text='<%# Bind("AssicurazioneMinimo") %>'></asp:Label>
                    </ItemTemplate>
                </asp:TemplateField>
                <asp:TemplateField HeaderText="Con.P" SortExpression="ContrassegnoPercentuale" Visible="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox2" runat="server" Text='<%# Bind("ContrassegnoPercentuale") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblContrPerc" runat="server" Text='<%# Bind("ContrassegnoPercentuale", "{0:F}") %>'></asp:Label>
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" />
                </asp:TemplateField>
                <asp:TemplateField HeaderText="Con.F" SortExpression="ContrassegnoFisso" Visible="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox3" runat="server" Text='<%# Bind("ContrassegnoFisso") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblContrFisso" runat="server" Text='<%# Bind("ContrassegnoFisso", "{0:F}") %>'></asp:Label>
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" />
                </asp:TemplateField>
                <asp:TemplateField HeaderText="Con.M" SortExpression="ContrassegnoMinimo" Visible="False">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox5" runat="server" Text='<%# Bind("ContrassegnoMinimo") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                        <asp:Label ID="lblContrMinimo" runat="server" Text='<%# Bind("ContrassegnoMinimo") %>'></asp:Label>
                    </ItemTemplate>
                </asp:TemplateField>
                <asp:BoundField DataField="PesoMax" HeaderText="Peso"
                 SortExpression="PesoMax" DataFormatString="{0:F}" Visible="False">
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle HorizontalAlign="Right" />
                </asp:BoundField>
                <asp:TemplateField HeaderText="Costo" SortExpression="CostoFisso">
                    <EditItemTemplate>
                        <asp:TextBox ID="TextBox6" runat="server" Text='<%# Bind("CostoFisso") %>'></asp:TextBox>
                    </EditItemTemplate>
                    <ItemTemplate>
                    <% If (Me.Session("IvaTipo") = 1) Then%>
                        <asp:Label ID="lblCosto" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue(Eval("CostoFisso")) %>'></asp:Label>
                    <%else %>
                        <asp:Label ID="Label9" runat="server" Text='<%# UiPriceFormatter.FormatStorefrontValue((Convert.ToDecimal(Eval("CostoFisso"), System.Globalization.CultureInfo.InvariantCulture)*((Convert.ToDecimal(Session("Iva_Vettori"), System.Globalization.CultureInfo.InvariantCulture)/100D)+1D))) %>'></asp:Label>
                    <%End If%>
                    </ItemTemplate>
                    <HeaderStyle HorizontalAlign="Right" />
                    <ItemStyle CssClass="ks-option-price" HorizontalAlign="Right" Wrap="False" />
                </asp:TemplateField>
            </Columns>
            <SelectedRowStyle BackColor="#FFFFC0" />
        </asp:GridView>
        </div>
        <asp:Panel ID="Panel_SpedizioneGratis" runat="server" Visible="False"
            Width="100%" CssClass="ks-free-shipping-card ks-special-free-option">
            <table>
                <tr>
                    <td style=" text-align:left; vertical-align:middle;">
                      <ccwc:RadioButton ID="rbSpedizioneGratis" runat="server" AutoPostBack="True" Checked='True'
                      Font-Bold="True" Font-Names="Arial" ForeColor="Red" GroupName="spedizione"
                      Text="" Value='<%#: Eval("Id") %>' aria-label="Spedizione gratuita per gli articoli del carrello" />
                    </td>
                    <td>
                        <i class="icon-delivery-2" aria-hidden="true"></i>
                    </td>
                    <td style="color:Red; font-weight:bold;">
                        <label for="<%= rbSpedizioneGratis.ClientID %>">Spedizione gratuita</label>
                    </td>
                </tr>
            </table>        
        </asp:Panel>
                </div>
    </asp:Panel>   
    </div>
        <asp:SqlDataSource ID="sdsVettori" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
            ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
            SelectCommand="SELECT vvettoricosti.Ordinamento, vvettoricosti.Informazioni, vvettoricosti.Descrizione, vvettoricosti.id, vvettoricosti.Abilitato, vvettoricosti.Web, vvettoricosti.Predefinito, vvettoricosti.AssicurazionePercentuale, vvettoricosti.AssicurazioneMinimo, vvettoricosti.ContrassegnoPercentuale, vvettoricosti.ContrassegnoFisso, vvettoricosti.ContrassegnoMinimo, vvettoricosti.Img, MIN(vvettoricosti.PesoMax) AS PesoMax, MIN(vvettoricosti.CostoFisso) AS CostoFisso FROM vvettoricosti INNER JOIN vettoricosti ON vvettoricosti.id = vettoricosti.VettoriId WHERE (vvettoricosti.Abilitato = 1) AND (vvettoricosti.Web = 1) AND (vvettoricosti.PesoMax >= @Peso) AND (vvettoricosti.AziendeId = @AziendaId) AND (vettoricosti.Soglia_Minima <= 0) GROUP BY vvettoricosti.Ordinamento, vvettoricosti.Descrizione, vvettoricosti.id, vvettoricosti.Abilitato, vvettoricosti.Web, vvettoricosti.Predefinito, vvettoricosti.AssicurazionePercentuale, vvettoricosti.ContrassegnoPercentuale, vvettoricosti.ContrassegnoFisso HAVING (vvettoricosti.id >= 0)">
            <SelectParameters>
                <asp:ControlParameter ControlID="tbPeso" Name="Peso" PropertyName="Text" Type="Decimal" />
                <asp:SessionParameter Name="AziendaID" SessionField="AziendaID" Type="Int32" />
            </SelectParameters>
        </asp:SqlDataSource>
        <asp:SqlDataSource ID="sdsVettoriPromo" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
            ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
            SelectCommand="SELECT vettori.id, vettori.CostoMinimo, vettori.Descrizione, vettori.Informazioni, vettori.Ordinamento, vettori.Predefinito, vettori.AssicurazionePercentuale, vettori.AssicurazioneMinimo, vettori.ContrassegnoPercentuale, vettori.ContrassegnoFisso, vettori.ContrassegnoMinimo, vettori.Promo_Data_Fine, vettori.Promo_Data_Inizio, vettori.Img, vettoricosti.CostoFisso, vettoricosti.Costo_Percentuale, vettoricosti.Soglia_Minima, vettoricosti.PesoMax FROM vettoricosti INNER JOIN vettori ON vettoricosti.VettoriId = vettori.id WHERE (vettori.Abilitato = 1) AND (vettori.Web = 1) AND (vettori.AziendeId = @AziendaId) AND (vettori.Promo = 1) AND (vettori.Promo_Data_Inizio <= CURDATE()) AND (vettori.Promo_Data_Fine >= CURDATE()) AND (LOCATE(CONCAT(';', @Param1, ';'), CONCAT(';', COALESCE(vettori.Listini_Abilitati,''), ';')) > 0) GROUP BY vettori.id, vettori.CostoMinimo, vettori.Descrizione, vettori.Informazioni, vettori.Ordinamento, vettori.Predefinito, vettori.AssicurazionePercentuale, vettori.AssicurazioneMinimo, vettori.ContrassegnoPercentuale, vettori.ContrassegnoFisso, vettori.ContrassegnoMinimo, vettori.Img, vettoricosti.CostoFisso, vettoricosti.Costo_Percentuale, vettoricosti.PesoMax, vettoricosti.Soglia_Minima, vettori.Listini_Abilitati, vettori.Promo_Data_Inizio, vettori.Promo_Data_Fine ORDER BY vettoricosti.Soglia_Minima">
            <SelectParameters>
                <asp:SessionParameter Name="Param1" SessionField="Listino" />
                <asp:SessionParameter Name="AziendaId" SessionField="AziendaId" />
            </SelectParameters>
        </asp:SqlDataSource>
		<div class="row ks-checkout-methods">
			<div class="col-12">
				<asp:Panel ID="pAssicurazione" runat="server" Width="100%"  Visible="true" style="overflow:hidden; margin-bottom: 15px"  CssClass="wrap ks-checkout-section ks-insurance-section">
                    <h5 class="title fw-semibold">Assicurazione <span class="ks-optional-label">Opzionale</span></h5>
                        <div class="d-flex align-items-center justify-content-between gap-3 py-2 flex-wrap ks-insurance-choice">
                            <label class="d-inline-flex align-items-center gap-2 m-0 body-text-3" for="<%= cbAssicurazione.ClientID %>">
                                <asp:CheckBox ID="cbAssicurazione" runat="server" AutoPostBack="True" />
                                <span>Aggiungi assicurazione spedizione</span>
                            </label>
                            <span class="text-primary fw-semibold"><asp:Label ID="lblAssicurazione" runat="server" Text="0,00" /></span>
                        </div>
                        <div class="d-none">
                            <asp:CheckBox ID="cbContrassegno" runat="server" AutoPostBack="True" />
                            <asp:Label ID="lblContrassegno" runat="server" Text="0,00" />
                        </div>
					<table cellpadding="1" width="100%">
					</table>
				</asp:Panel>   
			</div>
			<div class="col-12">
			  <asp:Panel ID="pPagamento" runat="server" Width="100%" Visible="true" CssClass="wrap ks-checkout-section ks-payment-section">
                    <h5 id="ksPaymentTitle" class="title fw-semibold"><i class="icon-money-bag" aria-hidden="true"></i> Scegli il pagamento</h5>
                    <p class="body-text-3 text-main-2 ks-section-help">Scegli come pagare. Potrai controllare tutti i dati nel riepilogo prima dell'invio.</p>
                    <asp:Label ID="lblPaymentSelectionMessage" runat="server" ClientIDMode="Predictable" CssClass="ks-alert ks-alert-danger d-block mb-2" EnableViewState="false" Visible="false" tabindex="-1" />
					<asp:SqlDataSource ID="sdsPagamento" runat="server" ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
						ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
						SelectCommand="WITH eligible_payment AS (SELECT p.id, p.AziendeID, p.Descrizione, p.Informazioni, p.Abilitato, p.Web, p.Ordinamento, p.Predefinito, p.CostoPercentuale, p.CostoFisso, p.CostoMassimo, p.NumeroOrdini, p.Contrassegno, p.OnLine, p.img, CASE WHEN EXISTS (SELECT 1 FROM utentirapporto ur WHERE ur.TipoPagamento=p.id AND ur.UtenteId=?UtenteID) THEN ?UtenteID ELSE NULL END AS UtenteId FROM pagamentitipo p WHERE p.Abilitato=1 AND p.CostoMassimo &gt;= ?CostoMassimo AND p.AziendeID=?AziendaID AND (p.Web=1 OR EXISTS (SELECT 1 FROM utentirapporto ur WHERE ur.TipoPagamento=p.id AND ur.UtenteId=?UtenteID)) AND p.OnLine IS NOT NULL AND p.CostoPercentuale IS NOT NULL AND p.CostoFisso IS NOT NULL), bank_config AS (SELECT DISTINCT b.AziendeId, b.PagamentiTipoId, b.URL1, b.URL2, b.Nome, b.shopLogin FROM vbancasella_azienda b INNER JOIN eligible_payment p ON p.id=b.PagamentiTipoId AND p.AziendeID=b.AziendeId WHERE b.Attivo=1 AND b.AziendeId=?AziendaID), bank_choices AS (SELECT b.AziendeId, b.PagamentiTipoId, b.URL1, b.URL2, b.Nome, b.shopLogin, COUNT(1) OVER (PARTITION BY b.AziendeId, b.PagamentiTipoId) AS ConfigCount FROM bank_config b) SELECT p.id, p.AziendeID, p.Descrizione, p.Informazioni, p.Abilitato, p.Web, p.Ordinamento, p.Predefinito, p.CostoPercentuale, p.CostoFisso, p.CostoMassimo, p.NumeroOrdini, p.Contrassegno, p.OnLine, p.img, p.UtenteId, COALESCE(b.URL1,'') AS URL1, COALESCE(b.URL2,'') AS URL2, COALESCE(b.Nome,'') AS Nome, COALESCE(b.shopLogin,'') AS shopLogin FROM eligible_payment p LEFT JOIN bank_choices b ON b.PagamentiTipoId=p.id AND b.AziendeId=p.AziendeID WHERE b.ConfigCount IS NULL OR (b.ConfigCount=1 AND NULLIF(TRIM(b.shopLogin),'') IS NOT NULL) ORDER BY p.Ordinamento, p.Descrizione, p.id">
					   <SelectParameters>
						   <asp:ControlParameter ControlID="tbTotale" Name="CostoMassimo" PropertyName="Text" />
						   <asp:SessionParameter Name="UtenteID" SessionField="UtentiID" />
						   <asp:SessionParameter Name="AziendaID" SessionField="AziendaID" />
						</SelectParameters>    
					</asp:SqlDataSource>
					<div id="gvPagamento_tooltip" role="group" aria-labelledby="ksPaymentTitle">
					<asp:GridView ID="gvPagamento" runat="server" CssClass="ks-checkout-grid ks-option-list"
					AutoGenerateColumns="False" CellPadding="1" DataSourceID="sdsPagamento"
					GridLines="None" Width="100%" ShowHeader="False" DataKeyNames="id">
						<Columns>
							<asp:TemplateField HeaderText="sel">
								<ItemTemplate>
									<ccwc:radiobutton id="rbPagamento" runat="server" checked='false'
										groupname="pagamento" value='<%# eval("id") %>' AutoPostBack="True" aria-label='<%# Eval("Descrizione") %>'></ccwc:radiobutton>
								</ItemTemplate>
                                <ItemStyle CssClass="ks-option-select" />
							</asp:TemplateField>
							<asp:TemplateField Visible="False">
							<ItemTemplate>
								<img class="ml-2" src='<%# "/Public/assets/images/pagamenti/" & Eval("Img") %>' title='<%#: Eval("Informazioni") %>' alt="" />
							</ItemTemplate>
							</asp:TemplateField>
							<asp:TemplateField HeaderText="id" InsertVisible="False" SortExpression="id" Visible="False">
								<EditItemTemplate>
									<asp:Label ID="Label1" runat="server" Text='<%#: Eval("id") %>'></asp:Label>
								</EditItemTemplate>
								<ItemTemplate>
									<asp:Label ID="lblId" runat="server" Text='<%# Bind("id") %>'></asp:Label>
								</ItemTemplate>
							</asp:TemplateField>
                            <asp:TemplateField HeaderText="Descrizione" SortExpression="Descrizione">
                                <ItemTemplate>
                                    <label class="ks-option-name" for='<%# CType(Container, System.Web.UI.Control).FindControl("rbPagamento").ClientID %>'><%#: Eval("Descrizione") %></label>
                                    <span class="ks-option-detail"><%#: Eval("Informazioni") %></span>
                                </ItemTemplate>
                                <ItemStyle CssClass="ks-option-copy" />
                            </asp:TemplateField>
							<asp:BoundField DataField="Predefinito" HeaderText="Predefinito" SortExpression="Predefinito"
								Visible="False" />
							<asp:TemplateField HeaderText="CostoP" SortExpression="CostoPercentuale">
								<EditItemTemplate>
									<asp:TextBox ID="TextBox1" runat="server" Text='<%# Bind("CostoPercentuale") %>'></asp:TextBox>
								</EditItemTemplate>
								<ItemTemplate>
									<asp:Label ID="lblCostoP" runat="server" Text='<%# Bind("CostoPercentuale", "{0:F}") %>'
										Visible="False"></asp:Label>
								</ItemTemplate>
								<ItemStyle HorizontalAlign="Right" />
							</asp:TemplateField>
							<asp:TemplateField HeaderText="CostoF" SortExpression="CostoFisso">
								<EditItemTemplate>
									<asp:TextBox ID="TextBox2" runat="server" Text='<%# Bind("CostoFisso") %>'></asp:TextBox>
								</EditItemTemplate>
								<ItemTemplate>
									<asp:Label ID="lblCostoF" runat="server" Text='<%# Bind("CostoFisso", "{0:F}") %>'
										Visible="False"></asp:Label>
								</ItemTemplate>
								<ItemStyle HorizontalAlign="Right" />
							</asp:TemplateField>
							<asp:TemplateField HeaderText="Contrassegno" SortExpression="Contrassegno" Visible="False">
								<EditItemTemplate>
									<asp:TextBox ID="TextBox3" runat="server" Text='<%# Bind("Contrassegno") %>'></asp:TextBox>
								</EditItemTemplate>
								<ItemTemplate>
									<asp:Label ID="lblContrassegno" runat="server" Text='<%# Bind("Contrassegno") %>'></asp:Label>
								</ItemTemplate>
							</asp:TemplateField>
							<asp:TemplateField HeaderText="ShopLogin" SortExpression="ShopLogin" Visible="False">
								<EditItemTemplate>
									<asp:TextBox ID="TextBox3" runat="server" Text='<%# Bind("ShopLogin") %>'></asp:TextBox>
								</EditItemTemplate>
								<ItemTemplate>
									<asp:Label ID="lblShopLogin" runat="server" Text='<%# Bind("ShopLogin") %>'></asp:Label>
								</ItemTemplate>
							</asp:TemplateField>
							<asp:TemplateField HeaderText="Costo">
								<ItemTemplate>
									<asp:Label ID="lblCosto" runat="server" Text='0,00'></asp:Label>
								</ItemTemplate>
								<ItemStyle CssClass="ks-option-price" HorizontalAlign="Right" Wrap="False" />
							</asp:TemplateField>
						</Columns>
						<SelectedRowStyle BackColor="#FFFFC0" />
						<HeaderStyle Font-Bold="False" Font-Size="8pt" HorizontalAlign="Left" ForeColor="#2050AF" />
						<AlternatingRowStyle BackColor="WhiteSmoke" BorderStyle="None" />
					</asp:GridView>
					</div>
				</asp:Panel>   
			</div>
			<!--<td>&nbsp;</td>-->
		</div>
        <div id="CheckoutCouponSlot" class="wrap ks-checkout-section ks-discount-section ks-checkout-coupon-slot">
            <div class="ks-coupon-slot-heading">
                <h5 class="title fw-semibold">Codice sconto</h5>
                <p class="body-text-3 text-main-2 ks-section-help">Hai un codice? Applicalo qui prima del riepilogo.</p>
            </div>
        </div>
    <asp:Panel ID="PnlFatturazione" runat="server" Width="100%" Visible="true" style="overflow:hidden;"  CssClass="wrap ks-checkout-section ks-billing-section">
                            <h5 class="title fw-semibold"><i class="icon-user" aria-hidden="true"></i> Dati di fatturazione</h5>
        <div class="ks-info-card-grid">
            <div class="ks-info-card ks-info-card-wide">
                <span class="ks-info-label">Intestatario</span>
                <strong><asp:Label ID="lblTab_RagioneSociale" runat="server" /></strong>
                <span><asp:Label ID="lblTab_Nome" runat="server" /></span>
            </div>
            <div class="ks-info-card">
                <span class="ks-info-label">Partita IVA</span>
                <strong><asp:Label ID="lblTab_pIva" runat="server" /></strong>
            </div>
            <div class="ks-info-card">
                <span class="ks-info-label">Codice fiscale</span>
                <strong><asp:Label ID="lblTab_CF" runat="server" /></strong>
            </div>
            <div class="ks-info-card ks-info-card-wide">
                <span class="ks-info-label">Indirizzo</span>
                <strong><asp:Label ID="lblTab_Indirizzo" runat="server" /></strong>
                <span><asp:Label ID="lblTab_Cap" runat="server" /> <asp:Label ID="lblTab_Citta" runat="server" /> (<asp:Label ID="lblTab_Provincia" runat="server" />)</span>
            </div>
            <div class="ks-info-card">
                <span class="ks-info-label">Email</span>
                <strong><asp:Label ID="lblTab_mail" runat="server" /></strong>
            </div>
            <div class="ks-info-card">
                <span class="ks-info-label">Telefono</span>
                <strong><asp:Label ID="lblTab_Tel" runat="server" /></strong>
            </div>
        </div>
        </asp:Panel>
		<div id="panel" runat="server" ClientIDMode="Static" style="display:none !important;" aria-hidden="true">
            <asp:Panel ID="PnlDestinazione" runat="server" Width="100%" Visible="False" GroupingText="Inserisci i dati"  CssClass="wrap ks-checkout-section ks-destination-section" style="display:none !important;">
							<h5 class="title fw-semibold">Gestisci destinazione</h5>
                <p class="body-text-3 text-main-2 ks-section-help">Aggiungi o modifica l'indirizzo di consegna mantenendo i dati reali già salvati nel tuo account.</p>
                <asp:ValidationSummary ID="vsDestinazione" runat="server" ValidationGroup="registrazione" CssClass="ks-validation-summary" HeaderText="Controlla i campi richiesti:" />
				<input type="hidden" runat="server" id="insOmod" ClientIDMode="Static">
                <div class="ks-preferred-destination">
                    <asp:CheckBox ID="CHKPREDEFINITO" runat="server" />
                    <span>Usa questa destinazione come predefinita</span>
                </div>
				<!--
                <asp:Label ID="LblDescrDest" runat="server" Text=""></asp:Label>
                <br />
                <asp:DropDownList runat="server" ID="LstDestinazione" AutoPostBack="True" Style="width:100%; display:none;"></asp:DropDownList>
                <br />
				-->
                 <table id="tblDestAlter" class="ks-dest-form" cellpadding="1" cellspacing="5" border="0" width="100%" runat="server">
	                    <tr>
	                        <td style="padding: 0 5px;" width="155px">Ragione Sociale&nbsp;/&nbsp;Cognome: *</td>
	                        <td>
	                            <asp:TextBox ID="tbRagioneSocialeA" CssClass="form-control ks-form-control" runat="server" Width="100%" MaxLength="100" ValidationGroup="registrazione" CausesValidation="True"></asp:TextBox>
	                            <asp:requiredfieldvalidator id="RFRagioneSocialeA" runat="server" Display="None" ControlToValidate="tbRagioneSocialeA"
		                       ErrorMessage="Campo Obbligatorio (Ragione Sociale)"></asp:requiredfieldvalidator>
	                        </td>
	                    </tr>
                    <tr>
                        <td style="padding: 0 5px;" width="155px">Nome:</td>
                        <td ><asp:TextBox ID="tbNomeA" CssClass="form-control ks-form-control" runat="server" Width="100%" MaxLength="50" ValidationGroup="registrazione" CausesValidation="True"></asp:TextBox>
                        </td>
                    </tr>        
                    <tr>
                        <td style="padding: 0 5px;" width="155px">Indirizzo: *</td>
                        <td ><asp:TextBox ID="tbIndirizzo2" CssClass="form-control ks-form-control" runat="server" Width="100%" MaxLength="100" ValidationGroup="registrazione" CausesValidation="True"></asp:TextBox>
                            <asp:requiredfieldvalidator id="RFIndirizzo2" runat="server" Display="None" ControlToValidate="tbIndirizzo2"
		                       ErrorMessage="Campo Obbligatorio (Indirizzo)"></asp:requiredfieldvalidator>
                        </td>
	                    </tr>
	                    <tr>
						<td style="padding: 0 5px;" width="155px">Cap *</td>
						<td>
							<asp:TextBox ID="tbCap2" CssClass="form-control ks-form-control" runat="server" AutoPostBack="true" OnTextChanged="City_Bind_Data2" Width="100%" MaxLength="5" ValidationGroup="registrazione" CausesValidation="True"></asp:TextBox>
							<asp:requiredfieldvalidator id="RFCap2" runat="server" Display="None" ControlToValidate="tbCap2"
						       ErrorMessage="Campo Obbligatorio (CAP)"></asp:requiredfieldvalidator>
						</td>
					</tr>
                    <tr>
                        <td style="padding: 0 5px;" width="155px">Città: *</td>
                        <td ><asp:DropDownList ID="ddlCitta2" CssClass="form-select ks-form-select" onSelectedIndexChanged="Province_Bind_Data2" AutoPostBack="true" runat="server" Width="100%" ValidationGroup="registrazione" CausesValidation="True"></asp:DropDownList>
                             <asp:requiredfieldvalidator id="RFCitta2" runat="server" Display="None" ControlToValidate="ddlCitta2"
		                       ErrorMessage="Campo Obbligatorio (Città)"></asp:requiredfieldvalidator>
                        </td>
                    </tr>
                    <tr>
                        <td style="padding: 0 5px;" width="155px">Provincia: *</td>
                        <td ><asp:TextBox ID="tbProvincia2" CssClass="form-control ks-form-control" ReadOnly="true" runat="server" Width="100%" ValidationGroup="registrazione" CausesValidation="True"></asp:TextBox>
                             <asp:requiredfieldvalidator id="RFProvincia2" runat="server" Display="None" ControlToValidate="tbProvincia2"
		                       ErrorMessage="Campo Obbligatorio (Provincia)"></asp:requiredfieldvalidator>
                        </td>
                    </tr>
                    <tr>
                        <td style="padding: 0 5px;" width="155px">Zona:</td>
                        <td ><asp:TextBox ID="tbZona" CssClass="form-control ks-form-control" runat="server" Width="100%" MaxLength="100" ValidationGroup="registrazione" CausesValidation="True"></asp:TextBox>
                        </td>
                    </tr>
                    <tr>
                        <td style="padding: 0 5px;" width="155px">Telefono: *</td>
                        <td ><asp:TextBox ID="tbTelefono2" CssClass="form-control ks-form-control" runat="server" Width="100%" MaxLength="100" ValidationGroup="registrazione" CausesValidation="True"></asp:TextBox>
                            <asp:requiredfieldvalidator id="RFTelefono2" runat="server" Display="None" ControlToValidate="tbTelefono2"
		                       ErrorMessage="Campo Obbligatorio (Telefono)"></asp:requiredfieldvalidator>
                        </td>
                    </tr>
                    <tr>
                        <td style="padding: 0 5px;" width="155px" valign="top">Nota destinazione:</td>
                        <td ><asp:TextBox ID="tbNote" CssClass="form-control ks-form-control" runat="server" Width="100%" MaxLength="255" ValidationGroup="registrazione" CausesValidation="True" TextMode="MultiLine" Rows="5"></asp:TextBox>
                        </td>
                    </tr>  
	                    <tr>
                        <td align="center" colspan="2" class="ks-dest-actions-cell">
                            <div class="ks-dest-actions">
                                <asp:Button ID="btnSalvaDest" CssClass="tf-btn ks-btn" runat="server" Text="Inserisci nuova destinazione" CausesValidation="true" ValidationGroup="registrazione" />
                                <asp:Button ID="btnModDest" CssClass="tf-btn ks-btn" runat="server" Text="Salva modifiche destinazione" CausesValidation="true" ValidationGroup="registrazione" />
                                <asp:Button ID="btnElimDest" CssClass="tf-btn btn-danger ks-btn" runat="server" Text="Elimina destinazione" CausesValidation="true" />
                                <asp:Button ID="btnAnnullaDest" CssClass="tf-btn btn-gray ks-btn" runat="server" Text="Annulla" CausesValidation="false" />
                            </div>
                        </td>
                    </tr>
                </table>
            </asp:Panel>
			</div>
		<asp:Panel ID="Panel_Note" runat="server" Width="100%" Visible="False" CssClass="wrap ks-checkout-section ks-note-section">
                    <h5 id="ksOrderNotesLabel" class="title fw-semibold">Note per l'ordine <span class="ks-optional-label">Opzionali</span></h5>
                <p id="ksOrderNotesHelp" class="body-text-3 text-main-2 ks-section-help">Aggiungi solo le indicazioni utili alla preparazione o alla consegna.</p>
				<asp:TextBox ID="txtNoteSpedizione" CssClass="form-control ks-form-control" TextMode="MultiLine" Rows="3" runat="server" Width="100%" MaxLength="255" aria-labelledby="ksOrderNotesLabel" aria-describedby="ksOrderNotesHelp ksOrderNotesCounter"></asp:TextBox>
                <p class="body-text-3 text-main-2 mt-2 mb-0">
                    <span id="ksOrderNotesCounter">0 / 255 caratteri</span>
                </p>
			</asp:Panel>
    <div class="line"></div>
        <div class="wrap ks-checkout-section ks-confirm-section">
            <div class="ks-confirm-copy">
                <h5 class="title fw-semibold">Passiamo al riepilogo</h5>
                <p class="body-text-3 text-main-2">Puoi ancora controllare e modificare i dati. L'ordine non verrà inviato in questo passaggio.</p>
            </div>
            <div class="ks-checkout-actions">
                <asp:LinkButton Visible="False" CausesValidation="false" ID="btSalvaPreventivo" runat="server" CssClass="tf-btn btn-gray" OnClientClick="javascript:visualizza_spinner_caricamento();">SALVA PREVENTIVO</asp:LinkButton>
                <asp:Button CausesValidation="false" ID="btnVaiConfermaOrdine" runat="server" CssClass="tf-btn" OnClick="btnVaiConfermaOrdine_Click" UseSubmitBehavior="true" Text="Rivedi ordine" />
            </div>
        </div>
        <asp:Panel ID="pnlCheckoutConfirm" runat="server" Visible="false" CssClass="wrap ks-checkout-section ks-final-confirm-section">
            <asp:HiddenField ID="hfCheckoutSubmitToken" runat="server" />
            <asp:CustomValidator ID="cvCheckoutShippingAddress" runat="server" ValidationGroup="checkoutSubmit" Display="None" EnableClientScript="false" ErrorMessage="Completa un indirizzo di spedizione valido." OnServerValidate="cvCheckoutSubmit_ServerValidate" />
            <asp:CustomValidator ID="cvCheckoutShippingMethod" runat="server" ValidationGroup="checkoutSubmit" Display="None" EnableClientScript="false" ErrorMessage="Seleziona un metodo di spedizione." OnServerValidate="cvCheckoutSubmit_ServerValidate" />
            <asp:CustomValidator ID="cvCheckoutPaymentMethod" runat="server" ValidationGroup="checkoutSubmit" Display="None" EnableClientScript="false" ErrorMessage="Seleziona un metodo di pagamento." OnServerValidate="cvCheckoutSubmit_ServerValidate" />
            <asp:CustomValidator ID="cvCheckoutTerms" runat="server" ValidationGroup="checkoutSubmit" Display="None" EnableClientScript="false" ErrorMessage="Accetta le Condizioni Generali di Vendita." OnServerValidate="cvCheckoutSubmit_ServerValidate" />
            <div class="ks-confirm-copy">
                <h5 class="title fw-semibold"><i class="icon-shield" aria-hidden="true"></i> Controlla e conferma</h5>
                <p class="body-text-3 text-main-2">L'ordine non è ancora stato inviato. Controlla dati, scelte e importi; puoi modificarli prima dell'invio.</p>
            </div>
            <div class="ks-final-confirm-grid">
                <div class="ks-final-confirm-card ks-final-address-card">
                    <span class="ks-info-label"><i class="icon-user" aria-hidden="true"></i> Fatturazione</span>
                    <strong><asp:Label ID="lblConfirmBillingName" runat="server" /></strong>
                    <span><asp:Label ID="lblConfirmBillingAddress" runat="server" /></span>
                </div>
                <div class="ks-final-confirm-card ks-final-address-card">
                    <span class="ks-info-label"><i class="icon-delivery-2" aria-hidden="true"></i> Indirizzo di consegna</span>
                    <strong><asp:Label ID="lblConfirmShippingName" runat="server" /></strong>
                    <span><asp:Label ID="lblConfirmShippingAddress" runat="server" /></span>
                </div>
                <div class="ks-final-confirm-card ks-final-method-card">
                    <span class="ks-info-label">Metodo di consegna</span>
                    <strong><asp:Label ID="lblConfirmShippingMethod" runat="server" /></strong>
                </div>
                <div class="ks-final-confirm-card ks-final-method-card">
                    <span class="ks-info-label">Pagamento</span>
                    <strong><asp:Label ID="lblConfirmPaymentMethod" runat="server" /></strong>
                </div>
                <div class="ks-final-confirm-card ks-final-confirm-card-wide">
                    <span class="ks-info-label">Note</span>
                    <strong><asp:Label ID="lblConfirmNotes" runat="server" /></strong>
                </div>
                <div class="ks-final-confirm-card ks-final-confirm-total">
                    <span class="ks-info-label">Totale ordine</span>
                    <strong><asp:Label ID="lblConfirmTotal" runat="server" /></strong>
                </div>
            </div>
            <p class="ks-final-review-help">Vuoi cambiare qualcosa? Puoi modificare spedizione e pagamento prima di inviare l'ordine.</p>
            <div id="FinalCheckoutActionsInlineSlot" class="ks-final-actions-inline-slot">
                <div class="ks-checkout-actions">
                    <asp:Button CausesValidation="false" ID="btnModificaCheckout" runat="server" CssClass="tf-btn btn-gray" OnClick="btnModificaCheckout_Click" UseSubmitBehavior="true" Text="Modifica spedizione e pagamento" />
                    <%if Session("DESTINAZIONEALTERNATIVA")=0 then %>
                        <div class="ks-checkout-consent" style="width:100%;margin:0 0 14px 0;">
                            <div style="display:flex;gap:10px;align-items:flex-start;">
                                <asp:CheckBox ID="chkTermsConsent" runat="server" ClientIDMode="Static" />
                                <label for="chkTermsConsent" class="body-text-3 text-main-2" style="margin:0;">
                                    Ho letto e accetto le
                                    <a href="condizioni-vendita.aspx" target="_blank" rel="noopener">condizioni di vendita</a>,
                                    le condizioni sul
                                    <a href="condizioni-vendita.aspx#diritto-recesso" target="_blank" rel="noopener">diritto di recesso</a>
                                    e la
                                    <a href="privacy.aspx" target="_blank" rel="noopener">Privacy Policy</a>.
                                </label>
                            </div>
                            <span id="ksTermsConsentFeedback" class="text-danger body-text-3" aria-live="polite"><asp:Label ID="lblTermsConsentError" runat="server" ClientIDMode="Static" EnableViewState="false" CssClass="text-danger body-text-3" /></span>
                        </div>
                        <asp:Button CausesValidation="true" ValidationGroup="checkoutSubmit" ID="btInviaOrdine" runat="server" CssClass="tf-btn" OnClientClick="return ksValidateCheckoutTermsConsent();" UseSubmitBehavior="true" Text="Invia ordine con obbligo di pagamento" />
                    <%else%>
                        <span class="tf-btn btn-gray" style="pointer-events:none;opacity:.6;">Conferma ordine e procedi al pagamento</span>
                    <%end if%>
                </div>
            </div>
            <div id="spinner_caricamento" style="text-align:center;display:none;padding-top:5px;padding-bottom:5px;">
                <div class="ks-inline-loader-text"><b>ATTENDERE L'INVIO AI NOSTRI SERVER</b></div>
                <span class="ks-inline-loader" role="status" aria-label="Invio in corso"></span>
            </div>
        </asp:Panel>
</asp:Panel>
    <script type="text/javascript">
        (function () {
            function updateTermsConsentError(checkbox, message) {
                var feedback = document.getElementById('ksTermsConsentFeedback');
                var error = document.getElementById('lblTermsConsentError') || feedback;
                if (error) error.textContent = message;
                if (!checkbox) return;

                var descriptions = (checkbox.getAttribute('aria-describedby') || '').split(/\s+/);
                var retained = [];
                for (var i = 0; i < descriptions.length; i++) {
                    if (descriptions[i] && descriptions[i] !== 'ksTermsConsentFeedback') retained.push(descriptions[i]);
                }
                if (message) {
                    if (feedback) retained.push('ksTermsConsentFeedback');
                    checkbox.setAttribute('aria-invalid', 'true');
                } else {
                    checkbox.removeAttribute('aria-invalid');
                }
                if (retained.length) checkbox.setAttribute('aria-describedby', retained.join(' '));
                else checkbox.removeAttribute('aria-describedby');
            }

            // Delegation follows the same input through the mobile footer and postback replacements.
            if (!document.ksTermsConsentRecoveryBound) {
                document.ksTermsConsentRecoveryBound = true;
                document.addEventListener('change', function (event) {
                    var checkbox = event.target;
                    if (checkbox && checkbox.id === 'chkTermsConsent' && checkbox.checked) {
                        updateTermsConsentError(checkbox, '');
                    }
                });
            }

            window.ksValidateCheckoutTermsConsent = function () {
                var checkbox = document.getElementById('chkTermsConsent');
                if (checkbox && !checkbox.checked) {
                    updateTermsConsentError(checkbox, 'Per proseguire devi accettare le Condizioni Generali di Vendita.');
                    checkbox.focus();
                    return false;
                }
                updateTermsConsentError(checkbox, '');
                if (typeof visualizza_spinner_caricamento === 'function') {
                    visualizza_spinner_caricamento();
                }
                return true;
            };

            function wireOrderNotesLimit() {
                var input = document.getElementById('<%= txtNoteSpedizione.ClientID %>');
                var counter = document.getElementById('ksOrderNotesCounter');
                var max = 255;
                if (!input) return;
                input.setAttribute('maxlength', max.toString());
                function updateCounter() {
                    if (input.value && input.value.length > max) {
                        input.value = input.value.substring(0, max);
                    }
                    if (counter) {
                        counter.innerHTML = (input.value ? input.value.length : 0) + ' / ' + max + ' caratteri';
                    }
                }
                input.oninput = updateCounter;
                updateCounter();
            }
            if (document.readyState === 'loading') {
                document.addEventListener('DOMContentLoaded', wireOrderNotesLimit);
            } else {
                wireOrderNotesLimit();
            }
        })();
    </script>
    <% If tOrdine IsNot Nothing AndAlso tOrdine.Visible Then %>
                </div>
                <div class="flat-sidebar-checkout ks-checkout-side">
                    <div class="tf-sidebar-checkout">
                        <div class="sidebar-checkout-content ks-order-summary-card">
                            <div class="sidebar-checkout-header">
                                <h5 class="fw-semibold">Riepilogo ordine</h5>
                            </div>

                            <div class="ks-sidebar-products">
                                <h6 class="fw-semibold">Prodotti</h6>
                                <ul class="list-product">
                                    <asp:Repeater ID="rpCheckoutSummaryGratis" runat="server" DataSourceID="sdsArticoli_Spedizione_Gratis">
                                        <ItemTemplate>
                                            <li class="item-product">
                                                <asp:HyperLink ID="lnkSummaryImg" runat="server" CssClass="img-product" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("ArticoliId") & "&TCid=" & Eval("TCId") %>'>
                                                    <asp:Image ID="imgSummary" runat="server" ImageUrl='<%# checkImg(Eval("Img1")) %>' AlternateText='<%# Convert.ToString(Eval("Descrizione1")) %>' />
                                                </asp:HyperLink>
                                                <div class="content-box">
                                                    <asp:HyperLink ID="lnkSummaryName" runat="server" CssClass="link-secondary body-md-2 fw-semibold" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("ArticoliId") & "&TCid=" & Eval("TCId") %>'>
                                                        <%# controllaLunghezzaTesto(Eval("Descrizione1"), 58) %>
                                                    </asp:HyperLink>
                                                    <div class="ks-summary-product-meta body-text-3">
                                                        <asp:PlaceHolder runat="server" Visible='<%# KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore")) <> "" %>'><span><%# Server.HtmlEncode(KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore"))) %></span></asp:PlaceHolder>
                                                        <span>Q.tà <strong><%# Eval("Qnt") %></strong></span>
                                                        <span class="ks-summary-free">Spedizione gratis</span>
                                                    </div>
                                                    <span class="price-text fw-semibold"><%# IIf(Me.Session("IvaTipo") = 1, UiPriceFormatter.FormatStorefrontValue(Eval("Importo")), UiPriceFormatter.FormatStorefrontValue(Eval("ImportoIvato"))) %></span>
                                                </div>
                                            </li>
                                        </ItemTemplate>
                                    </asp:Repeater>

                                    <asp:Repeater ID="rpCheckoutSummaryStandard" runat="server" DataSourceID="sdsArticoli">
                                        <ItemTemplate>
                                            <li class="item-product">
                                                <asp:HyperLink ID="lnkSummaryImg" runat="server" CssClass="img-product" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("ArticoliId") & "&TCid=" & Eval("TCId") %>'>
                                                    <asp:Image ID="imgSummary" runat="server" ImageUrl='<%# checkImg(Eval("Img1")) %>' AlternateText='<%# Convert.ToString(Eval("Descrizione1")) %>' />
                                                </asp:HyperLink>
                                                <div class="content-box">
                                                    <asp:HyperLink ID="lnkSummaryName" runat="server" CssClass="link-secondary body-md-2 fw-semibold" NavigateUrl='<%# "~/articolo.aspx?id=" & Eval("ArticoliId") & "&TCid=" & Eval("TCId") %>'>
                                                        <%# controllaLunghezzaTesto(Eval("Descrizione1"), 58) %>
                                                    </asp:HyperLink>
                                                    <div class="ks-summary-product-meta body-text-3">
                                                        <asp:PlaceHolder runat="server" Visible='<%# KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore")) <> "" %>'><span><%# Server.HtmlEncode(KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore"))) %></span></asp:PlaceHolder>
                                                        <span>Q.tà <strong><%# Eval("Qnt") %></strong></span>
                                                        <span><%# Eval("Codice") %></span>
                                                    </div>
                                                    <span class="price-text fw-semibold"><%# IIf(Me.Session("IvaTipo") = 1, UiPriceFormatter.FormatStorefrontValue(Eval("Importo")), UiPriceFormatter.FormatStorefrontValue(Eval("ImportoIvato"))) %></span>
                                                </div>
                                            </li>
                                        </ItemTemplate>
                                    </asp:Repeater>
                                </ul>
                            </div>

                            <div class="d-flex justify-content-between mt-3">
                                <span class="fw-medium">Imponibile</span>
                                <span><%= lblImponibile.Text %></span>
                            </div>
                            <div class="d-flex justify-content-between mt-2">
                                <span class="fw-medium">Spedizione</span>
                                <span><%= lblSpeseSped.Text %></span>
                            </div>
                            <div class="d-flex justify-content-between mt-2">
                                <span class="fw-medium">Assicurazione</span>
                                <span><%= lblSpeseAss.Text %></span>
                            </div>
                            <div class="d-flex justify-content-between mt-2">
                                <span class="fw-medium">IVA</span>
                                <span><%= lblIva.Text %></span>
                            </div>
                            <div class="d-flex justify-content-between mt-2">
                                <span class="fw-medium">Pagamento</span>
                                <span><%= lblPagamento.Text %></span>
                            </div>
                            <div class="d-flex justify-content-between mt-2">
                                <span class="fw-medium">Sconto</span>
                                <span><%= lblBuonoSconto.Text %></span>
                            </div>

                            <div class="d-flex justify-content-between mt-3 pt-3 border-top ks-checkout-grand-total">
                                <span class="fw-semibold">Totale</span>
                                <span class="fw-semibold"><%= lblTotale.Text %></span>
                            </div>

                            <div class="mt-3 body-text-3 text-secondary ks-sidebar-terms-note">
                                Controlla il riepilogo prima di inviare l'ordine nel passaggio finale.
                            </div>
                            <div class="ks-checkout-trust-list">
                                <div class="ks-checkout-trust-item">
                                    <i class="icon-shield"></i>
                                    <span>Pagamento gestito in ambiente sicuro</span>
                                </div>
                                <div class="ks-checkout-trust-item">
                                    <i class="icon-headphone-2"></i>
                                    <span>Assistenza pre e post vendita</span>
                                </div>
                                <div class="ks-checkout-trust-item">
                                    <i class="icon-delivery-2"></i>
                                    <span>Spese aggiornate in base a vettore e destinazione</span>
                                </div>
                            </div>
                        </div>
                    </div>
                </div>
                <div id="FinalCheckoutActionsMobileSlot" class="ks-final-actions-mobile-slot" aria-hidden="true"></div>
            </div>
        </div>
    </section>
    <% End If %>

    <asp:PlaceHolder ID="RecommendedProductsPanel" runat="server" Visible="false">
        <asp:Literal ID="RecommendedProductsHtml" runat="server" />
    </asp:PlaceHolder>

</asp:Panel> 
<asp:validationsummary id="ValidationSummary1" runat="server" HeaderText="Attenzione!" ShowMessageBox="True" ShowSummary="False"></asp:validationsummary>
		                
    <!--<script type="text/javascript" language="Javascript" src="Public/script/slide.js"> </script> -->
	<!-- Controllo se esiste l'immagine -->

<asp:Panel ID="pLegacyCheckoutBindings" runat="server" Visible="false" style="display:none;">
    <asp:Label ID="lblTab_Cell" runat="server" />
    <asp:Label ID="lblTab_Cognome" runat="server" />
    <asp:Label ID="lblTab_Email" runat="server" />
    <asp:Label ID="lblTab_Fax" runat="server" />
    <asp:Label ID="lblTab_Nazione" runat="server" />
    <asp:Label ID="lblTab_PivaLegacyOld" runat="server" />
    <asp:Label ID="lblTab_SedeLegale" runat="server" />
    <asp:Label ID="lblTab_Telefono" runat="server" />
    <asp:Label ID="lblTab_Utente" runat="server" />
    <asp:Label ID="lblTab_Email2" runat="server" />
    <asp:Label ID="lblTab_PivaLegacyUpper" runat="server" />
</asp:Panel>
</asp:Content>
