<%@ Control Language="VB" AutoEventWireup="false" CodeFile="VenditeMulticanaleView.ascx.vb" Inherits="KeepStoreMarketplaceSalesView" %>
<table aria-label="Ordini marketplace">
  <thead><tr>
    <th scope="col">Canale</th><th scope="col">Account</th><th scope="col">Ordine</th><th scope="col">Documento</th>
    <th scope="col">Totale</th><th scope="col">Stato marketplace</th>
    <th scope="col">Residuo</th><th scope="col">Documenti di evasione e tracking</th>
  </tr></thead>
  <tbody>
    <asp:Repeater ID="SalesRows" runat="server">
      <ItemTemplate>
        <tr class="order" data-channel="<%#: Eval("Channel") %>" data-account="<%#: Eval("AccountId") %>" data-order="<%#: Eval("ExternalOrderId") %>">
          <td><%#: Eval("Channel") %></td><td><%#: Eval("AccountId") %></td><td><%#: Eval("ExternalOrderId") %></td>
          <td data-field="document"><%#: Eval("DocumentNumber") %></td>
          <td><%#: Eval("Total") %> <%#: Eval("Currency") %></td>
          <td data-field="status"><%#: Eval("Status") %></td>
          <td data-field="residue"><%#: Eval("Residual") %></td>
          <td data-field="deliveries">
            <asp:Repeater runat="server" DataSource='<%# Eval("Deliveries") %>'>
              <ItemTemplate>
                <div><span data-field="delivery"><%#: Eval("Document") %></span>
                  <span data-field="tracking">Tracking <%#: Eval("Tracking") %></span></div>
              </ItemTemplate>
            </asp:Repeater>
            <asp:PlaceHolder runat="server" Visible='<%# Convert.ToBoolean(Eval("DeliveryWithheld")) %>'>
              <span data-field="delivery-withheld">Alcuni documenti hanno accesso riservato.</span>
            </asp:PlaceHolder>
            <asp:PlaceHolder runat="server" Visible='<%# Not Convert.ToBoolean(Eval("DeliveryWithheld")) AndAlso DirectCast(Eval("Deliveries"), System.Data.DataTable).Rows.Count = 0 %>'>
              —
            </asp:PlaceHolder>
          </td>
        </tr>
      </ItemTemplate>
    </asp:Repeater>
  </tbody>
</table>
<asp:PlaceHolder ID="OrdersAtLimit" runat="server" Visible="false"><p>Mostrati i primi 100 ordini.</p></asp:PlaceHolder>
<asp:PlaceHolder ID="NoOrders" runat="server" Visible="false"><p data-outcome="no-orders">Nessun ordine per gli account autorizzati.</p></asp:PlaceHolder>
<section>
  <h2>Scorte per canale</h2>
  <table aria-label="Scorte per account e offerta">
    <thead><tr>
      <th scope="col">Canale</th><th scope="col">Account</th><th scope="col">SKU</th>
      <th scope="col">Da pubblicare</th><th scope="col">Ultima rilettura</th>
      <th scope="col">Revisione abbinamento</th><th scope="col">Lettura UTC</th><th scope="col">Stato</th>
    </tr></thead>
    <tbody>
      <asp:Repeater ID="StockRows" runat="server">
        <ItemTemplate>
          <tr class="stock" data-channel="<%#: Eval("Channel") %>" data-account="<%#: Eval("AccountId") %>"
              data-sku="<%#: Eval("SellerSku") %>" data-remote-sku="<%#: Eval("RemoteSku") %>">
            <td><%#: Eval("Channel") %></td><td><%#: Eval("AccountId") %></td><td><%#: Eval("SellerSku") %></td>
            <td data-field="desired"><%#: Eval("Desired") %></td>
            <td data-field="observed"><%#: Eval("Observed") %></td>
            <td data-field="revision"><%#: Eval("Revision") %></td>
            <td data-field="observed-at"><%#: Eval("ObservedAt") %></td>
            <td data-field="stock-status"><%#: Eval("StockStatus") %></td>
          </tr>
        </ItemTemplate>
      </asp:Repeater>
    </tbody>
  </table>
  <asp:PlaceHolder ID="StocksAtLimit" runat="server" Visible="false"><p>Mostrate le prime 100 offerte.</p></asp:PlaceHolder>
  <asp:PlaceHolder ID="NoStocks" runat="server" Visible="false"><p data-outcome="no-stocks">Nessuna offerta collegata agli account autorizzati.</p></asp:PlaceHolder>
</section>
<section aria-labelledby="linked-offers-heading">
  <h2 id="linked-offers-heading">Offerte collegate</h2>
  <asp:PlaceHolder ID="LinkedOffersTable" runat="server" Visible="false">
    <div class="table-responsive">
      <table class="table">
        <caption>Amazon Italia, eBay Italia e TikTok Shop Italia</caption>
        <thead><tr>
          <th scope="col">Canale</th><th scope="col">Account</th><th scope="col">ID inserzione</th><th scope="col">SKU</th><th scope="col">ASIN</th>
          <th scope="col">Variante marketplace</th><th scope="col">ID articolo KeepStore</th>
          <th scope="col">Variante KeepStore</th><th scope="col">Stato abbinamento</th>
          <th scope="col">Invio prezzo</th><th scope="col">Invio scorte</th><th scope="col">Azione</th>
        </tr></thead>
        <tbody>
          <asp:Repeater ID="LinkedOfferRows" runat="server">
            <ItemTemplate>
              <tr class="linked-offer">
                <td><%#: Eval("ChannelName") %></td>
                <td><%#: Eval("AccountId") %></td><td><%#: Eval("ListingKey") %></td><td><%#: Eval("SellerSku") %></td>
                <td><%#: Eval("Asin") %></td>
                <td><%#: Eval("RemoteVariant") %></td><td><%#: Eval("ArticleId") %></td>
                <td><%#: Eval("LocalVariant") %></td><td><%#: Eval("MatchStatus") %></td>
                <td data-field="sync-price"><%#: If(Convert.ToBoolean(Eval("SyncPrice")), "Attivo", "Sospeso") %></td>
                <td data-field="sync-stock"><%#: If(Convert.ToBoolean(Eval("SyncStock")), "Attivo", "Sospeso") %></td>
                <td>
                  <asp:PlaceHolder runat="server" Visible='<%# Convert.ToBoolean(Eval("CanConfirm")) %>'>
                    <a href="?mhOfferta=<%#: Eval("OfferId") %>#conferma-abbinamento">Abbina articolo</a>
                  </asp:PlaceHolder>
                  <asp:PlaceHolder runat="server" Visible='<%# Convert.ToBoolean(Eval("CanPublishPrice")) OrElse Convert.ToBoolean(Eval("CanPublishStock")) %>'>
                    <a href="?mhInvii=<%#: Eval("OfferId") %>#impostazioni-invio">Impostazioni invio</a>
                  </asp:PlaceHolder>
                </td>
              </tr>
            </ItemTemplate>
          </asp:Repeater>
        </tbody>
      </table>
    </div>
  </asp:PlaceHolder>
  <asp:PlaceHolder ID="LinkedOffersAtLimit" runat="server" Visible="false"><p>Mostrate fino a 100 offerte per canale.</p></asp:PlaceHolder>
  <asp:PlaceHolder ID="NoLinkedOffers" runat="server" Visible="false"><p>Nessuna offerta collegata per gli account autorizzati.</p></asp:PlaceHolder>
</section>
