<%@ Page Language="VB" AutoEventWireup="false" CodeFile="stato-riparazione.aspx.vb" Inherits="stato_riparazione" EnableViewState="false" %>
<!DOCTYPE html>
<html lang="it">
<head runat="server">
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="robots" content="noindex, nofollow" />
    <title>La tua riparazione</title>
    <%-- GESTIONALE-ASSISTENZA-4: pagina senza Page.master, perche il master riscrive l'indirizzo (con il codice) in un campo della pagina.
         Nessun pixel, nessun banner, nessuna risorsa esterna. --%>
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/stato-riparazione.css") %>?v=20261228b" />
    <link rel="stylesheet" href="<%= ThemeManager.Asset("css/tenant-accent.css") & "?v=20261120-accent-1b" %>" />
    <%= KeepStoreTenantAccent.StyleTag(Context) %>
</head>
<body class="ks-rip" data-ks-company="<%= CompanyAttribute %>">
    <header class="ks-rip-testata"><asp:Literal ID="ltMarchio" runat="server" Mode="PassThrough" /></header>
    <main class="ks-rip-foglio">
        <asp:Literal ID="ltRiparazione" runat="server" Mode="PassThrough" />
        <asp:PlaceHolder ID="phMessaggio" runat="server" Visible="false">
            <div class="ks-rip-fascia"><h1 class="ks-rip-titolo"><asp:Literal ID="ltTitolo" runat="server" Mode="Encode" /></h1></div>
            <p class="ks-rip-scheda ks-rip-avviso"><asp:Literal ID="ltTesto" runat="server" Mode="Encode" /></p>
        </asp:PlaceHolder>
        <asp:Literal ID="ltRecapiti" runat="server" Mode="PassThrough" />
    </main>
</body>
</html>
