<%@ Page Language="VB" AutoEventWireup="false" EnableViewState="false" EnableSessionState="False" %>
<script runat="server">
    ' GESTIONALE-ASSISTENZA-4. Link corto della riparazione: https://sito/r/?K7M4QX9P2B porta a stato-riparazione.aspx, che risponde anche ai codici sbagliati.
    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
        Response.AppendHeader("X-Robots-Tag", "noindex, nofollow")
        Dim code As String = AssistenzaStatoWeb.ParseCode(Request.QueryString.GetValues(CType(Nothing, String)))
        Response.Redirect("~/stato-riparazione.aspx" & If(code Is Nothing, String.Empty, "?c=" & code), False)
        Context.ApplicationInstance.CompleteRequest()
    End Sub
</script>
