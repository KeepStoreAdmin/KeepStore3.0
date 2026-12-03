<%@ Page Language="VB" AutoEventWireup="false" CodeFile="vetrina_interna.aspx.vb" Inherits="vetrina_interna" %>
<!DOCTYPE html>
<html lang="it">
<head runat="server">
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="robots" content="noindex, nofollow" />
    <title>Vetrina</title>
    <%-- VETRINA-INTERNA-REFRESH-1A: solo risorse del sito (la CSP blocca i siti esterni), percorsi nuovi sotto Public/assets/keepstore. --%>
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/vetrina-interna.css") %>?v=20261203" />
</head>
<body class="ks-vetrina-pagina">
    <form id="form1" runat="server" class="ks-vetrina-form">
        <div style="display:none;">
            <asp:SqlDataSource ID="SqlData_ArticoliVetrina" runat="server"
                ConnectionString="<%$ ConnectionStrings:EntropicConnectionString %>"
                ProviderName="<%$ ConnectionStrings:EntropicConnectionString.ProviderName %>"
                SelectCommand="SELECT vsuperarticoli.Descrizione1, vsuperarticoli.Descrizione2, vsuperarticoli.DescrizioneLunga, vsuperarticoli.Marche_img, vsuperarticoli.MarcheDescrizione, vsuperarticoli.Ean, vsuperarticoli.id, vsuperarticoli.Codice, vsuperarticoli.Img1, vsuperarticoli.NListino, vsuperarticoli.PrezzoIvato, bollini_vetrina.path, vsuperarticoli.InOfferta, vsuperarticoli.OfferteQntMinima, vsuperarticoli.PrezzoPromoIvato FROM vetrinainterna INNER JOIN vsuperarticoli ON vetrinainterna.idArticolo = vsuperarticoli.id LEFT OUTER JOIN bollini_vetrina ON vetrinainterna.id_bollino = bollini_vetrina.idBollino WHERE (vsuperarticoli.NListino = @NListino) Limit 200">
                <SelectParameters>
                    <asp:Parameter Name="NListino" Type="Int32" />
                </SelectParameters>
            </asp:SqlDataSource>
        </div>
        <div class="ks-vetrina" id="ksVetrina">
            <asp:Repeater ID="Repeater1" runat="server" DataSourceID="SqlData_ArticoliVetrina" EnableViewState="false">
                <ItemTemplate>
                    <div class="ks-slide" data-ks-slide="1">
                        <div class="ks-slide__foto">
                            <img class="ks-slide__img" alt="" src='<%# ThemeManager.ProductImageUrl(Eval("img1")) %>' />
                            <asp:Image ID="imgBollino" runat="server" CssClass="ks-slide__bollino" AlternateText="" Visible="false" />
                        </div>
                        <div class="ks-slide__testo">
                            <p class="ks-slide__marca"><asp:Literal ID="ltMarca" runat="server" Mode="Encode" /></p>
                            <h2 class="ks-slide__titolo"><asp:Literal ID="ltTitolo" runat="server" Mode="Encode" /></h2>
                            <asp:Literal ID="ltPrezzo" runat="server" Mode="PassThrough" />
                        </div>
                    </div>
                </ItemTemplate>
            </asp:Repeater>
            <div class="ks-vetrina__piede" aria-hidden="true">
                <span class="ks-vetrina__contatore" id="ksVetrinaContatore"></span>
                <span class="ks-vetrina__barra"><span class="ks-vetrina__avanzamento" id="ksVetrinaAvanzamento"></span></span>
            </div>
        </div>
    </form>
    <script src="<%= ThemeManager.Asset("js/vetrina-interna.js") %>?v=20261203"></script>
</body>
</html>
