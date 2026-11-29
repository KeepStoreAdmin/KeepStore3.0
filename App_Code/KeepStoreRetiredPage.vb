Option Strict On
Option Explicit On

Imports System
Imports System.Web

' LEGACY-PAGES-CLEANUP-1A. Ponte per le pagine ritirate (decisione del PO 2026-11-29: pagine vecchie senza link, regola di AGENTS.md «ritirare una pagina con un
' ponte 301/410»). Una pagina ritirata resta un file di una sola direttiva, `<%@ Page Language="VB" AutoEventWireup="false" Inherits="KeepStoreRetiredPage" %>`
' (oppure `<%@ WebHandler Language="VB" Class="KeepStoreRetiredHandler" %>` per un .ashx), senza code-behind. Risponde SEMPRE 410 con un testo fisso, per
' qualunque metodo (GET, HEAD, POST, postback) e parametro: nessun accesso al database, nessuna lettura della richiesta, nessuna eco, nessuna cache. Si sovrascrive
' ProcessRequest e NON si chiama MyBase: non parte il ciclo della pagina (ViewState, validazione, eventi, master). Stesso contratto di export_amazon.aspx.vb.
' Elenco delle pagine ritirate e prova: Tools\Test-KeepStoreRetiredPages.ps1.
Public Class KeepStoreRetiredPage
    Inherits System.Web.UI.Page

    Public Const GoneText As String = "Pagina non piu disponibile"

    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        WriteGone(context)
    End Sub

    Public Shared Sub WriteGone(ByVal context As HttpContext)
        Dim r As HttpResponse = context.Response
        r.Clear()
        r.StatusCode = 410
        r.StatusDescription = "Gone"
        r.TrySkipIisCustomErrors = True
        r.Cache.SetCacheability(HttpCacheability.NoCache)
        r.Cache.SetNoStore()
        r.ContentType = "text/plain"
        r.Charset = "utf-8"
        r.Write(GoneText)
    End Sub
End Class

Public Class KeepStoreRetiredHandler
    Implements IHttpHandler

    Public ReadOnly Property IsReusable As Boolean Implements IHttpHandler.IsReusable
        Get
            Return True
        End Get
    End Property

    Public Sub ProcessRequest(ByVal context As HttpContext) Implements IHttpHandler.ProcessRequest
        KeepStoreRetiredPage.WriteGone(context)
    End Sub
End Class
