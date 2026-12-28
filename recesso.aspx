<%@ Page Language="VB" MasterPageFile="~/Page.master" AutoEventWireup="false" CodeFile="recesso.aspx.vb" Inherits="recesso" MaintainScrollPositionOnPostback="false" %>

<asp:Content ID="TitleContent" ContentPlaceHolderID="TitleContent" runat="server">Recesso dal contratto</asp:Content>

<asp:Content ID="HeadContent" ContentPlaceHolderID="HeadContent" runat="server">
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/withdrawal-ui.css") %>?v=20261228-withdrawal-print-1a" />
</asp:Content>

<asp:Content ID="MainContent" ContentPlaceHolderID="MainContent" runat="server">
    <div class="tf-sp-1 pb-0">
        <div class="container">
            <div class="tf-breadcrumb-wrap">
                <div class="tf-breadcrumb-list">
                    <a href="Default.aspx" class="text">Home</a>
                    <i class="icon icon-arrow-right"></i>
                    <span class="text">Recesso dal contratto</span>
                </div>
            </div>
        </div>
    </div>

    <section class="flat-spacing">
        <div class="container">
            <asp:Literal ID="litSheet" runat="server" EnableViewState="false" />
            <div class="ks-withdrawal">
                <asp:Panel ID="pnlBrand" runat="server" Visible="false" CssClass="ks-receipt__brand">
                    <asp:Image ID="imgBrand" runat="server" Visible="false" />
                    <address><asp:Literal ID="litBrand" runat="server" /></address>
                </asp:Panel>
                <h1 class="ks-page-title ks-withdrawal__title"><asp:Literal ID="litTitleIcon" runat="server" EnableViewState="false" /><asp:Literal ID="litTitle" runat="server" Mode="Encode" Text="Reso: recedere dal contratto" /></h1>

                <asp:Panel ID="pnlMessage" runat="server" Visible="false" CssClass="ks-withdrawal__message" role="alert" tabindex="-1">
                    <asp:Literal ID="litMessage" runat="server" Mode="Encode" />
                </asp:Panel>

                <asp:Panel ID="pnlOff" runat="server" Visible="false">
                    <p>Per recedere da un acquisto scrivi al negozio indicando il numero dell'ordine e i prodotti che vuoi restituire.</p>
                    <p><asp:HyperLink ID="lnkOffMail" runat="server" CssClass="link" Visible="false" /></p>
                    <p><a class="link" href="Contattaci.aspx">Contatti del negozio</a></p>
                </asp:Panel>

                <asp:Panel ID="pnlChoose" runat="server" Visible="false">
                    <asp:PlaceHolder ID="phOrders" runat="server" Visible="false">
                        <p>Scegli l'ordine che vuoi restituire, tutto o in parte.</p>
                        <ul class="ks-withdrawal__orders">
                            <asp:Repeater ID="rptOrders" runat="server" EnableViewState="false">
                                <ItemTemplate>
                                    <li><a href='<%# "recesso.aspx?ordine=" & Eval("DocumentId") %>'><span>Ordine n. <%# Eval("Number") %></span><span class="ks-withdrawal__muted"><%# OrderDateText(Eval("OrderDate")) %></span></a></li>
                                </ItemTemplate>
                            </asp:Repeater>
                        </ul>
                    </asp:PlaceHolder>
                    <asp:PlaceHolder ID="phSignIn" runat="server" Visible="false">
                        <p>Se hai un account, accedi: trovi l'ordine gi&agrave; compilato e scegli solo i prodotti.</p>
                        <p><asp:HyperLink ID="lnkSignIn" runat="server" CssClass="tf-btn btn-fill ks-withdrawal__button">Accedi e scegli l'ordine</asp:HyperLink></p>
                    </asp:PlaceHolder>
                    <p><asp:LinkButton ID="btnOpenForm" runat="server" CssClass="link" CausesValidation="false" OnClick="btnOpenForm_Click">Continua senza accesso, scrivendo il numero dell'ordine</asp:LinkButton></p>
                </asp:Panel>

                <asp:Panel ID="pnlForm" runat="server" Visible="false" DefaultButton="btnContinue">
                    <p class="ks-withdrawal__step">Passo 1 di 2</p>
                    <asp:PlaceHolder ID="phAccountForm" runat="server" Visible="false">
                        <h2 class="ks-withdrawal__heading"><asp:Literal ID="litOrder" runat="server" Mode="Encode" /></h2>
                        <p>Scegli i prodotti e quanti pezzi vuoi restituire.</p>
                        <ul class="ks-withdrawal__lines">
                            <asp:Repeater ID="rptLines" runat="server">
                                <ItemTemplate>
                                    <li>
                                        <img class="ks-withdrawal__photo" src="<%# HttpUtility.HtmlAttributeEncode(KeepStoreWithdrawalView.PhotoUrl(Container.DataItem)) %>" alt="" width="64" height="64" />
                                        <asp:HiddenField ID="hfRow" runat="server" Value='<%# Eval("RowId") %>' />
                                        <asp:Label ID="lblQty" runat="server" AssociatedControlID="ddlQty"><span><%# HttpUtility.HtmlEncode(Convert.ToString(Eval("Description"))) %></span> <span class="ks-withdrawal__muted"><%# HttpUtility.HtmlEncode(Convert.ToString(Eval("Code"))) %></span></asp:Label>
                                        <asp:DropDownList ID="ddlQty" runat="server" CssClass="ks-withdrawal__qty" />
                                    </li>
                                </ItemTemplate>
                            </asp:Repeater>
                        </ul>
                    </asp:PlaceHolder>
                    <asp:PlaceHolder ID="phOpenForm" runat="server" Visible="false">
                        <div class="ks-withdrawal__pair">
                            <div class="ks-withdrawal__field">
                                <asp:Label runat="server" AssociatedControlID="txtNumber">Numero dell'ordine</asp:Label>
                                <asp:TextBox ID="txtNumber" runat="server" MaxLength="30" inputmode="numeric" />
                            </div>
                            <div class="ks-withdrawal__field">
                                <asp:Label runat="server" AssociatedControlID="txtYear">Anno dell'ordine</asp:Label>
                                <asp:TextBox ID="txtYear" runat="server" MaxLength="4" inputmode="numeric" />
                            </div>
                        </div>
                        <div class="ks-withdrawal__field">
                            <asp:Label runat="server" AssociatedControlID="txtProducts">Prodotti che vuoi restituire</asp:Label>
                            <asp:TextBox ID="txtProducts" runat="server" TextMode="MultiLine" Rows="3" aria-describedby="ksProductsHelp" />
                            <span id="ksProductsHelp" class="ks-withdrawal__muted">Scrivi nome e quantit&agrave;, oppure &laquo;tutto l'ordine&raquo;.</span>
                        </div>
                    </asp:PlaceHolder>
                    <div class="ks-withdrawal__field">
                        <asp:Label runat="server" AssociatedControlID="txtName">Nome e cognome</asp:Label>
                        <asp:TextBox ID="txtName" runat="server" MaxLength="120" autocomplete="name" />
                    </div>
                    <div class="ks-withdrawal__field">
                        <asp:Label runat="server" AssociatedControlID="txtEmail">E-mail per la conferma</asp:Label>
                        <asp:TextBox ID="txtEmail" runat="server" MaxLength="180" TextMode="Email" autocomplete="email" />
                    </div>
                    <asp:Panel ID="pnlReason" runat="server" Visible="false" CssClass="ks-withdrawal__field">
                        <asp:Label runat="server" AssociatedControlID="ddlReason">Motivo (facoltativo)</asp:Label>
                        <asp:DropDownList ID="ddlReason" runat="server" />
                    </asp:Panel>
                    <div class="ks-withdrawal__field">
                        <asp:Label ID="lblReason" runat="server" AssociatedControlID="txtReason">Motivo (facoltativo)</asp:Label>
                        <asp:TextBox ID="txtReason" runat="server" TextMode="MultiLine" Rows="2" />
                    </div>
                    <asp:Panel ID="pnlReturn" runat="server" Visible="false" CssClass="ks-withdrawal__address">
                        <h3>Indirizzo per la restituzione</h3>
                        <address><asp:Literal ID="litReturnTo" runat="server" /></address>
                        <p><asp:Literal ID="litReturnCost" runat="server" Mode="Encode" /></p>
                        <p class="ks-withdrawal__muted">Dopo l'invio ricevi il numero da mettere nel pacco.</p>
                    </asp:Panel>
                    <div class="ks-withdrawal__actions">
                        <asp:Button ID="btnContinue" runat="server" Text="Continua" CssClass="tf-btn btn-fill ks-withdrawal__button" CausesValidation="false" OnClick="btnContinue_Click" />
                        <asp:HyperLink ID="lnkCancel" runat="server" CssClass="link" NavigateUrl="~/recesso.aspx">Annulla</asp:HyperLink>
                    </div>
                </asp:Panel>

                <asp:Panel ID="pnlCheck" runat="server" Visible="false">
                    <p class="ks-withdrawal__step">Passo 2 di 2</p>
                    <h2 class="ks-withdrawal__heading">Controlla e conferma</h2>
                    <div class="ks-withdrawal__text"><asp:Literal ID="litCheck" runat="server" Mode="Encode" /></div>
                    <h3 class="ks-withdrawal__info-title">Che cosa succede dopo</h3>
                    <ol class="ks-withdrawal__next">
                        <li><asp:Literal ID="litNextReceipt" runat="server" Mode="Encode" /></li>
                        <li><asp:Literal ID="litNextReturn" runat="server" Mode="Encode" /></li>
                        <li>Ricevi il rimborso con lo stesso mezzo di pagamento dell'ordine, salvo diverso accordo.</li>
                    </ol>
                    <div class="ks-withdrawal__actions">
                        <asp:Button ID="btnConfirm" runat="server" Text="Conferma recesso" CssClass="tf-btn btn-fill ks-withdrawal__button" CausesValidation="false" OnClick="btnConfirm_Click" />
                        <asp:LinkButton ID="btnBack" runat="server" CssClass="link" CausesValidation="false" OnClick="btnBack_Click">Torna indietro</asp:LinkButton>
                    </div>
                </asp:Panel>

                <asp:Panel ID="pnlDone" runat="server" Visible="false" CssClass="ks-receipt">
                    <p class="ks-withdrawal__done" role="status"><asp:Literal ID="litDone" runat="server" Mode="Encode" /></p>
                    <p class="ks-withdrawal__noprint"><asp:Literal ID="litDelivery" runat="server" Mode="Encode" /></p>
                    <dl class="ks-receipt__facts">
                        <div><dt>Numero del recesso</dt><dd><asp:Literal ID="litFactReference" runat="server" Mode="Encode" /></dd></div>
                        <div><dt>Ordine</dt><dd><asp:Literal ID="litFactOrder" runat="server" Mode="Encode" /></dd></div>
                        <div><dt>Inviato il</dt><dd><asp:Literal ID="litFactSent" runat="server" Mode="Encode" /></dd></div>
                        <div><dt>Stato</dt><dd><asp:Literal ID="litState" runat="server" Mode="Encode" /></dd></div>
                    </dl>
                    <asp:PlaceHolder ID="phReceiptLines" runat="server" Visible="false">
                        <h3 class="ks-withdrawal__info-title">Prodotti che restituisci</h3>
                        <ul class="ks-withdrawal__lines">
                            <asp:Repeater ID="rptReceiptLines" runat="server">
                                <ItemTemplate>
                                    <li>
                                        <img class="ks-withdrawal__photo" src="<%# HttpUtility.HtmlAttributeEncode(KeepStoreWithdrawalView.PhotoUrl(Container.DataItem)) %>" alt="" width="64" height="64" />
                                        <span class="ks-receipt__name"><%# HttpUtility.HtmlEncode(Convert.ToString(Eval("Description"))) %> <span class="ks-withdrawal__muted"><%# HttpUtility.HtmlEncode(Convert.ToString(Eval("Code"))) %></span></span>
                                        <span class="ks-receipt__qty"><%# KeepStoreWithdrawal.FormatQuantity(CDec(Eval("Quantity"))) %> pz</span>
                                    </li>
                                </ItemTemplate>
                            </asp:Repeater>
                        </ul>
                    </asp:PlaceHolder>
                    <asp:PlaceHolder ID="phWhatNow" runat="server">
                    <h3 class="ks-withdrawal__info-title">Che cosa fare adesso</h3>
                    <ol class="ks-withdrawal__next">
                        <li>Prepara il pacco e metti dentro il numero <strong><asp:Literal ID="litReference" runat="server" Mode="Encode" /></strong>.</li>
                        <li><asp:Literal ID="litShipTo" runat="server" Mode="Encode" /></li>
                        <li>Conserva la prova di spedizione fino al rimborso.</li>
                    </ol>
                    </asp:PlaceHolder>
                    <h3 class="ks-withdrawal__info-title">Testo della dichiarazione</h3>
                    <div class="ks-withdrawal__text ks-withdrawal__text--receipt"><asp:Literal ID="litReceipt" runat="server" Mode="Encode" /></div>
                    <div class="ks-withdrawal__actions ks-withdrawal__noprint">
                        <button type="button" class="tf-btn btn-fill ks-withdrawal__button" onclick="window.print()"><asp:Literal ID="litPrint" runat="server" EnableViewState="false" Text="Stampa la ricevuta" /></button>
                        <asp:LinkButton ID="btnResend" runat="server" CssClass="link" CausesValidation="false" Visible="false" OnClick="btnResend_Click">Invia di nuovo la ricevuta</asp:LinkButton>
                        <asp:HyperLink ID="lnkOrder" runat="server" CssClass="link" Visible="false">Torna all'ordine</asp:HyperLink>
                    </div>
                    <asp:PlaceHolder ID="phNoPrinter" runat="server" Visible="false" EnableViewState="false">
                        <p class="ks-withdrawal__muted ks-withdrawal__noprint">Il foglio ha le istruzioni per il pacco, l'etichetta e il tagliando. Non hai una stampante? Scrivi il numero del recesso su un foglio, mettilo nel pacco e scrivi l'indirizzo all'esterno.</p>
                    </asp:PlaceHolder>
                </asp:Panel>

                <asp:Panel ID="pnlInfo" runat="server" Visible="false" CssClass="ks-withdrawal__noprint">
                    <details class="ks-withdrawal__info">
                        <summary>Informazioni sul diritto di recesso</summary>
                        <asp:Literal ID="litInfo" runat="server" EnableViewState="false" />
                    </details>
                </asp:Panel>
            </div>
        </div>
    </section>
</asp:Content>
