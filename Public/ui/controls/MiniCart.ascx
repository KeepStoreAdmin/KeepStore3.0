<%@ Control Language="VB" AutoEventWireup="false" CodeFile="MiniCart.ascx.vb" Inherits="MiniCart" %>

<div class="offcanvas offcanvas-end popup-style popup-shopping-cart" tabindex="-1" id="ksMiniCartCanvas" aria-labelledby="ksMiniCartLabel">
    <div class="canvas-header">
        <div class="ks-mini-cart-heading">
            <h5 class="title fw-semibold" id="ksMiniCartLabel">Il tuo carrello <span class="ks-mini-cart-count"><span class="visually-hidden">articoli nel carrello: </span><span data-ks-cart-count><asp:Literal ID="litMiniCartCount" runat="server" Text="0" /></span></span></h5>
        </div>
        <button type="button" class="icon-close icon-close-popup link ks-mini-cart-close" data-bs-dismiss="offcanvas" aria-label="Chiudi"></button>
    </div>

    <p class="ks-mini-quantity-status" data-ks-mini-quantity-status role="status" aria-live="polite" aria-atomic="true"></p>
    <div class="ks-mini-cart-content">
        <asp:PlaceHolder ID="phMiniCartEmpty" runat="server" Visible="false">
            <div class="offcanvas-body">
                <div class="minicart-empty text-center">
                    <span class="ks-mini-empty-icon icon-shop-cart-1" aria-hidden="true"></span>
                    <asp:PlaceHolder ID="phMiniCartEmptyStandard" runat="server">
                    <h6>Il tuo carrello è vuoto</h6>
                    <p>Scegli i prodotti dal catalogo: li ritroverai qui.</p>
                    <a class="tf-btn btn-fill w-100" href="articoli.aspx">Vai al catalogo</a>
                    </asp:PlaceHolder>
                    <asp:PlaceHolder ID="phMiniCartLogin" runat="server" Visible="false">
                    <h6>Accedi per usare il carrello</h6>
                    <p>Prezzi e carrello sono riservati ai clienti registrati.</p>
                    <a class="tf-btn btn-fill w-100" href="/login.aspx?ReturnUrl=%2fcarrello.aspx" rel="nofollow">Accedi o registrati</a>
                    </asp:PlaceHolder>
                </div>
            </div>
        </asp:PlaceHolder>

        <asp:PlaceHolder ID="phMiniCartList" runat="server" Visible="false">
            <div class="offcanvas-body">
                <div class="ks-mini-cart-toolbar">
                    <span>Articoli nel carrello</span>
                    <asp:Literal ID="litMiniClearCart" runat="server" />
                </div>

                <asp:PlaceHolder ID="phMiniMoreItems" runat="server" Visible="false">
                    <p class="ks-mini-more-items"><asp:Literal ID="litMiniMoreItems" runat="server" /> <a href="/carrello.aspx" class="link js-ks-cart-context" data-ks-cart-full-link>Vedi il carrello completo</a>.</p>
                </asp:PlaceHolder>

                <asp:Repeater ID="rptMiniCart" runat="server">
                    <ItemTemplate>
                        <article class="ks-mini-cart-item">
                            <a class="flex-shrink-0 ks-mini-product-link" href='<%# GetProductUrl(Eval("ArticoliId"), Eval("TCId")) %>' aria-label='<%# ProductLinkLabelAttr(Eval("Descrizione1")) %>'>
                                <img class="rounded ks-mini-product-image" src='<%# GetProductImg(Eval("Img1")) %>' alt="" />
                            </a>

                            <div class="ks-mini-cart-info">
                                <a class="link ks-mini-product-title" href='<%# GetProductUrl(Eval("ArticoliId"), Eval("TCId")) %>'>
                                    <%# Server.HtmlEncode(Convert.ToString(Eval("Descrizione1"))) %>
                                </a>
                                <asp:PlaceHolder runat="server" Visible='<%# KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore")) <> "" %>'><p class="body-text-3 text-main-2 mb-0"><span><%# Server.HtmlEncode(KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore"))) %></span></p></asp:PlaceHolder>

                            </div>

                            <div class="ks-mini-remove-wrap">
                                <button type="submit" form="ksNativeCartForm" name="ksCartAction" value='<%# BuildRemoveCartActionValue(Eval("Id")) %>'
                                    class="btn btn-sm btn-outline-secondary ks-mini-remove" title='<%# RemoveLabelAttr(Eval("Descrizione1")) %>' aria-label='<%# RemoveLabelAttr(Eval("Descrizione1")) %>'><span class="icon-close" aria-hidden="true"></span><span class="visually-hidden"><%# RemoveLabelText(Eval("Descrizione1")) %></span></button>
                            </div>
                            <%# RenderQuantityControl(Container.DataItem) %>
                            <dl class="ks-mini-cart-costs">
                                <div>
                                    <dt>Prezzo unitario</dt>
                                    <dd><%# GetUnitPriceText(Eval("Prezzo"), Eval("PrezzoIvato")) %></dd>
                                </div>
                                <div>
                                    <dt>Totale articolo</dt>
                                    <dd><%# GetLineTotalText(Eval("Importo"), Eval("ImportoIvato")) %></dd>
                                </div>
                            </dl>
                        </article>
                    </ItemTemplate>
                </asp:Repeater>
            </div>

            <div class="ks-mini-cart-footer">
                <div class="ks-mini-cart-total">
                    <span>Totale articoli</span>
                    <strong><asp:Label ID="lblMiniCartTotale" runat="server" Text="0,00" /></strong>
                </div>
                <p class="ks-mini-cart-total-note"><asp:Literal ID="litMiniVatNote" runat="server" /> Spedizione e pagamento nel checkout.</p>

                <a class="tf-btn btn-fill w-100 js-ks-cart-context ks-mini-cart-primary" href="/carrello.aspx" data-ks-cart-full-link>Vai al carrello</a>
                <button class="tf-btn btn-line w-100 ks-mini-cart-continue" type="button" data-bs-dismiss="offcanvas">Continua lo shopping</button>
            </div>
        </asp:PlaceHolder>
    </div>
</div>
