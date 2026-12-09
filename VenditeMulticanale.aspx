<%@ Page Language="VB" MasterPageFile="~/Page.master" AutoEventWireup="false" CodeFile="VenditeMulticanale.aspx.vb" Inherits="KeepStoreMarketplaceSalesPage" EnableViewState="false" %>
<%@ Register Src="~/VenditeMulticanaleView.ascx" TagName="Sales" TagPrefix="mh" %>
<asp:Content ID="SalesTitle" ContentPlaceHolderID="TitleContent" runat="server">Vendite multicanale</asp:Content>
<asp:Content ID="SalesContent" ContentPlaceHolderID="MainContent" runat="server">
    <h1>Vendite multicanale</h1>
    <asp:PlaceHolder ID="AccessRequired" runat="server" Visible="false">
        <p data-outcome="login"><asp:HyperLink ID="SignIn" runat="server" NavigateUrl="~/login.aspx">Accedi a KeepStore</asp:HyperLink></p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="AccessDenied" runat="server" Visible="false">
        <p data-outcome="denied">Accesso a Vendite multicanale riservato agli operatori autorizzati.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="FeatureDisabled" runat="server" Visible="false">
        <p data-outcome="disabled">Vendite multicanale non è attiva su questa installazione.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="ContractUnavailable" runat="server" Visible="false">
        <p data-outcome="contract-unavailable">Il contratto dati delle vendite multicanale non è disponibile. Nessun dato è stato letto.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="ReadUnavailable" runat="server" Visible="false">
        <p data-outcome="unavailable">Riepilogo temporaneamente non disponibile. Riprova più tardi.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="MatchDenied" runat="server" Visible="false">
        <p data-outcome="match-denied" role="alert">Conferma non autorizzata. Riapri l'offerta dalla griglia per verificare l'accesso.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="MatchInvalid" runat="server" Visible="false">
        <p data-outcome="match-invalid" role="alert">Inserisci un ID articolo valido. Lascia vuota la variante per un articolo standard.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="MatchRejected" runat="server" Visible="false">
        <p data-outcome="match-rejected" role="alert">Conferma respinta. Verifica la revisione dell'offerta e la disponibilità di articolo e variante nel magazzino e nel listino del profilo.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="MatchUnavailable" runat="server" Visible="false">
        <p data-outcome="match-unavailable" role="alert">Esito della conferma non disponibile. Rileggi l'offerta prima di riprovare.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="MatchConfirmed" runat="server" Visible="false">
        <p data-outcome="match-confirmed" role="status">Abbinamento confermato. Gli invii automatici di prezzo e scorte per l'offerta sono disattivati.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="MatchEditor" runat="server" Visible="false">
        <section id="conferma-abbinamento" aria-labelledby="match-heading">
            <h2 id="match-heading">Conferma abbinamento</h2>
            <p id="MatchOfferContext" runat="server"></p>
            <div class="form-group">
                <label for="MatchArticle">ID articolo KeepStore</label>
                <input id="MatchArticle" name="ksOfferMatchArticle" class="form-control" type="number" min="1" value="<%: MatchArticleValue %>" />
            </div>
            <div class="form-group">
                <label for="MatchVariant">ID variante KeepStore</label>
                <input id="MatchVariant" name="ksOfferMatchVariant" class="form-control" type="number" min="1" value="<%: MatchVariantValue %>" aria-describedby="match-variant-help" />
                <p id="match-variant-help">Lascia vuoto per un articolo senza varianti.</p>
            </div>
            <p>La conferma disattiva gli invii automatici di prezzo e scorte per questa offerta.</p>
            <input type="hidden" name="ksOfferMatchToken" value="<%: MatchTokenValue %>" />
            <button type="submit" name="ksOfferMatchAction" value="confirm" class="btn btn-primary">Conferma abbinamento</button>
            <a href="VenditeMulticanale.aspx#linked-offers-heading">Annulla</a>
        </section>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="PublishDenied" runat="server" Visible="false">
        <p data-outcome="publish-denied" role="alert">Modifica degli invii non autorizzata per questa offerta.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="PublishRejected" runat="server" Visible="false">
        <p data-outcome="publish-rejected" role="alert">Modifica respinta. Riapri l'offerta e verifica l'abbinamento e le impostazioni del profilo.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="PublishUnavailable" runat="server" Visible="false">
        <p data-outcome="publish-unavailable" role="alert">Impostazioni degli invii non disponibili. Rileggi l'offerta prima di riprovare.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="PublishSaved" runat="server" Visible="false">
        <p data-outcome="publish-saved" role="status">Abilitazione salvata in KeepStore.</p>
    </asp:PlaceHolder>
    <asp:PlaceHolder ID="PublishEditor" runat="server" Visible="false">
        <section id="impostazioni-invio" aria-labelledby="publication-heading">
            <h2 id="publication-heading">Impostazioni invio</h2>
            <p id="PublishOfferContext" runat="server"></p>
            <asp:PlaceHolder ID="PublishPriceCommand" runat="server" Visible="false">
                <button type="submit" name="ksOfferPublishToken" value="<%: PublishPriceToken %>" class="btn btn-primary"><%: PublishPriceAction %></button>
            </asp:PlaceHolder>
            <asp:PlaceHolder ID="PublishStockCommand" runat="server" Visible="false">
                <button type="submit" name="ksOfferPublishToken" value="<%: PublishStockToken %>" class="btn btn-primary"><%: PublishStockAction %></button>
            </asp:PlaceHolder>
            <a href="VenditeMulticanale.aspx#linked-offers-heading">Torna alle offerte</a>
        </section>
    </asp:PlaceHolder>
    <mh:Sales ID="Results" runat="server" Visible="false" />
</asp:Content>
