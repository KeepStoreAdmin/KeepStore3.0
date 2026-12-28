Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic

' CSP del sito (GCR-OPTIN-1A). Una sola fonte per il testo della policy stretta, usata da KeepStoreSecurity.AddSecurityHeaders per ogni pagina.
' La versione per l'attivazione di Recensioni dei clienti su Google aggiunge SOLO due direttive, costruite sulle stesse fonti di default-src
' (un script-src o un frame-src espliciti sostituiscono il ripiego su default-src: se non ripetessero self, inline, eval, data e blob
' le pagine perderebbero permessi che hanno oggi). Misurato in un browser vero: bastano apis.google.com per lo script e
' www.google.com per la finestra. Quella allargata si imposta solo sulle pagine che emettono lo snippet.
Public NotInheritable Class KeepStoreContentSecurityPolicy
    Private Sub New()
    End Sub

    Private Const DefaultSources As String = "'self' 'unsafe-inline' 'unsafe-eval' data: blob:"
    Private Const FrameSources As String = "'self' data: blob:"
    Public Const GoogleScriptHost As String = "https://apis.google.com"
    Public Const GoogleFrameHost As String = "https://www.google.com"
    Public Const GoogleStoreWidgetScriptHost As String = "https://www.gstatic.com"

    Public Shared Function Strict() As String
        Return "default-src " & DefaultSources & "; " &
               "img-src 'self' data: blob:; " &
               "media-src 'self' data: blob:; " &
               "font-src 'self' data:; " &
               "connect-src 'self' *; " &
               "frame-ancestors 'self';"
    End Function

    ' CSP composta (META-PIXEL-1A): una sola funzione per qualunque combinazione di terzi sulla stessa pagina. SafeSetHeader SOSTITUISCE l'intestazione: due funzioni
    ' "WithX" chiamate in sequenza si cancellerebbero a vicenda (il widget di Google e il pixel di Meta stanno sulle stesse pagine). I bit: 1 sondaggio Google (apis.google.com),
    ' 2 widget Google (www.gstatic.com), 4 pixel Meta (script da connect.facebook.net e immagine da www.facebook.com); i frame di www.google.com servono solo a Google.
    ' TIKTOK-PIXEL-1A: bit 8 pixel TikTok (script e immagine dai tre host della guida ufficiale alla CSP; connect-src e gia aperto; nessun frame-src per gli schemi
    ' bytedance: e sslocal: delle app, non richiesti da un browser normale).
    ' Senza bit si ottiene la policy stretta; i bit sconosciuti si ignorano; script-src e frame-src ripetono le fonti di default-src.
    Public Const FlagGoogleSurvey As Integer = 1
    Public Const FlagGoogleStoreWidget As Integer = 2
    Public Const FlagMetaPixel As Integer = 4
    Public Const MetaScriptHost As String = "https://connect.facebook.net"
    Public Const MetaImageHost As String = "https://www.facebook.com"
    Public Const FlagTikTokPixel As Integer = 8
    Public Const TikTokHosts As String = "https://analytics.tiktok.com https://analytics-ipv6.tiktokw.us https://ads.tiktok.com"

    Public Shared Function Compose(ByVal flags As Integer) As String
        Dim scripts As New List(Of String)()
        If (flags And FlagGoogleSurvey) <> 0 Then scripts.Add(GoogleScriptHost)
        If (flags And FlagGoogleStoreWidget) <> 0 Then scripts.Add(GoogleStoreWidgetScriptHost)
        If (flags And FlagMetaPixel) <> 0 Then scripts.Add(MetaScriptHost)
        If (flags And FlagTikTokPixel) <> 0 Then scripts.Add(TikTokHosts)
        Dim imageSources As String = "'self' data: blob:" & If((flags And FlagMetaPixel) <> 0, " " & MetaImageHost, "") & If((flags And FlagTikTokPixel) <> 0, " " & TikTokHosts, "")
        Dim policy As String = "default-src " & DefaultSources & "; " &
                               "img-src " & imageSources & "; " &
                               "media-src 'self' data: blob:; " &
                               "font-src 'self' data:; " &
                               "connect-src 'self' *; " &
                               "frame-ancestors 'self';"
        If scripts.Count > 0 Then policy &= " script-src " & DefaultSources & " " & String.Join(" ", scripts.ToArray()) & ";"
        If (flags And (FlagGoogleSurvey Or FlagGoogleStoreWidget)) <> 0 Then policy &= " frame-src " & FrameSources & " " & GoogleFrameHost & ";"
        Return policy
    End Function

    Public Shared Function WithGoogleStoreWidget() As String
        Return Compose(FlagGoogleStoreWidget)
    End Function

    Public Shared Function WithGoogleCustomerReviews() As String
        Return Compose(FlagGoogleSurvey)
    End Function

    ' Referrer-Policy per percorso: solo l'origine (strict-origin) come referrer dalle pagine con segreti nell'indirizzo (token di reimpostazione, conferma ordine, dati del compratore, ritorni dai
    ' gateway). Con la politica di default il referrer verso una pagina dello stesso sito e l'URL intero: un pixel di terzi (rl) lo porterebbe a Meta.
    Private Shared ReadOnly OriginOnlyReferrerPages As String() = New String() {
        "~/resetpassword.aspx", "~/ordine.aspx", "~/ordine_coupon.aspx", "~/bancasella.aspx", "~/paypalreturn.aspx", "~/paypalcheckout.aspx", "~/paypalpay.aspx",
        "~/login.aspx", "~/documentidettaglio.aspx", "~/pagamento.aspx", "~/newsletter-conferma.aspx", "~/vetrina_interna.aspx", "~/stato-riparazione.aspx"}
    Public Const DefaultReferrerPolicy As String = "strict-origin-when-cross-origin"
    ' NON no-referrer: un POST di modulo da una pagina con no-referrer parte con Origin: null e il login (EnsureLoginPostOrigin) e il banner lo rifiuterebbero (403).
    Public Const OriginOnlyReferrerPolicy As String = "strict-origin"

    Public Shared Function ReferrerPolicyFor(ByVal appRelativeVirtualPath As String) As String
        If appRelativeVirtualPath IsNot Nothing Then
            For Each page As String In OriginOnlyReferrerPages
                If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return OriginOnlyReferrerPolicy
            Next
        End If
        Return DefaultReferrerPolicy
    End Function
End Class
