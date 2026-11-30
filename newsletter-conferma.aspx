<%@ Page Language="VB" MasterPageFile="~/Page.master" AutoEventWireup="false" CodeFile="newsletter-conferma.aspx.vb" Inherits="newsletter_conferma" %>

<asp:Content ID="TitleContent" ContentPlaceHolderID="TitleContent" runat="server">
    Conferma iscrizione newsletter
</asp:Content>

<asp:Content ID="MainContent" ContentPlaceHolderID="MainContent" runat="server">
    <%-- NEWSLETTER-DOUBLE-OPTIN-1A: pagina del link nell'e-mail di conferma. Aprire il link (GET) non conferma nulla: lettori di posta e antivirus
         aprono i link da soli. La conferma avviene solo con il pulsante (POST), poi si torna qui senza il codice nell'indirizzo. --%>
    <div class="tf-sp-1 pb-0">
        <div class="container">
            <div class="tf-breadcrumb-wrap">
                <div class="tf-breadcrumb-list">
                    <a href="<%= ResolveUrl("~/Default.aspx") %>" class="text">Home</a>
                    <i class="icon icon-arrow-right"></i>
                    <span class="text">Newsletter</span>
                </div>
            </div>
        </div>
    </div>
    <section class="flat-spacing">
        <div class="container">
            <div class="row justify-content-center">
                <div class="col-xl-6 col-lg-7 col-md-9">
                    <div class="ks-auth-card ks-newsletter-confirm">
                        <h1 class="title fw-semibold mb-2 ks-page-title">Conferma l'iscrizione alla newsletter</h1>

                        <asp:Panel ID="pnlConfirm" runat="server" Visible="false">
                            <p class="body-text-3 mb-4">Premi il pulsante per confermare che vuoi ricevere la newsletter con offerte e novità a questo indirizzo e-mail.</p>
                            <asp:Button ID="btnConfirm" runat="server" CssClass="tf-btn w-100 text-white" Text="Conferma l'iscrizione" CausesValidation="false" />
                        </asp:Panel>

                        <asp:Panel ID="pnlDone" runat="server" Visible="false">
                            <div class="alert alert-success" role="status">Iscrizione confermata: riceverai la newsletter con offerte e novità. Se un giorno non vorrai piu riceverla, basta scriverci.</div>
                            <a href="<%= ResolveUrl("~/Default.aspx") %>" class="tf-btn w-100 text-white">Torna al negozio</a>
                        </asp:Panel>

                        <asp:Panel ID="pnlAlready" runat="server" Visible="false">
                            <div class="alert alert-success" role="status">Questa iscrizione e gia confermata: non serve altro.</div>
                            <a href="<%= ResolveUrl("~/Default.aspx") %>" class="tf-btn w-100 text-white">Torna al negozio</a>
                        </asp:Panel>

                        <asp:Panel ID="pnlInvalid" runat="server" Visible="false">
                            <div class="alert alert-warning" role="alert">Il link di conferma non e valido o e scaduto. Se vuoi ricevere la newsletter, scrivici dalla pagina dei contatti.</div>
                            <a href="<%= ResolveUrl("~/Contattaci.aspx") %>" class="tf-btn w-100 text-white">Contattaci</a>
                        </asp:Panel>

                        <asp:Panel ID="pnlRetry" runat="server" Visible="false">
                            <div class="alert alert-warning" role="alert">In questo momento non riusciamo a confermare l'iscrizione. Riprova tra qualche minuto con lo stesso link.</div>
                        </asp:Panel>
                    </div>
                </div>
            </div>
        </div>
    </section>
</asp:Content>
