Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Concurrent
Imports System.Collections.Generic
Imports System.Globalization

' SITE-BANNER-CLICK-1A (progetto BANNER-UNICO-1A): regole pure del conteggio dei click sui banner, senza HTTP ne database
' (le prova Tools/Test-SiteBannerClick.ps1 compilandole da sole). Il conteggio e un minimo indicativo: nel dubbio non si conta.
Public NotInheritable Class StorefrontBannerClickPolicy
    Public Const MaximumBodyBytes As Integer = 64
    Public Const MaximumIdDigits As Integer = 9

    Private Sub New()
    End Sub

    ' Provenienza: almeno una delle due intestazioni; Sec-Fetch-Site, se c'e, solo "same-origin"; Origin, se c'e, uguale a
    ' schema, host e porta della richiesta ("null", un percorso o credenziali = altra provenienza).
    Public Shared Function IsSameOrigin(ByVal fetchSite As String, ByVal origin As String,
                                        ByVal requestScheme As String, ByVal requestHost As String, ByVal requestPort As Integer) As Boolean
        Dim site As String = If(fetchSite, String.Empty).Trim()
        Dim originText As String = If(origin, String.Empty).Trim()
        If site.Length = 0 AndAlso originText.Length = 0 Then Return False
        If site.Length > 0 AndAlso Not String.Equals(site, "same-origin", StringComparison.OrdinalIgnoreCase) Then Return False
        If originText.Length > 0 Then
            Dim originUri As Uri = Nothing
            If Not Uri.TryCreate(originText, UriKind.Absolute, originUri) Then Return False
            If originUri.UserInfo.Length > 0 OrElse originUri.AbsolutePath <> "/" OrElse originUri.Query.Length > 0 OrElse
               originUri.Fragment.Length > 0 OrElse originText.EndsWith("/", StringComparison.Ordinal) Then Return False
            If Not String.Equals(originUri.Scheme, requestScheme, StringComparison.OrdinalIgnoreCase) OrElse
               Not String.Equals(originUri.Host, requestHost, StringComparison.OrdinalIgnoreCase) OrElse
               originUri.Port <> requestPort Then Return False
        End If
        Return True
    End Function

    ' Corpo: esattamente "id=<intero positivo>", senza zeri iniziali, al massimo nove cifre, nient'altro.
    Public Shared Function TryParseBody(ByVal body As String, ByRef bannerId As Integer) As Boolean
        bannerId = 0
        If body Is Nothing OrElse Not body.StartsWith("id=", StringComparison.Ordinal) Then Return False
        Dim digits As String = body.Substring(3)
        If digits.Length = 0 OrElse digits.Length > MaximumIdDigits OrElse digits(0) = "0"c Then Return False
        For Each c As Char In digits
            If c < "0"c OrElse c > "9"c Then Return False
        Next
        bannerId = Integer.Parse(digits, NumberStyles.None, CultureInfo.InvariantCulture)
        Return bannerId > 0
    End Function

    Public Shared Function IsFormContentType(ByVal contentType As String) As Boolean
        Dim mediaType As String = If(contentType, String.Empty).Split(";"c)(0).Trim()
        Return String.Equals(mediaType, "application/x-www-form-urlencoded", StringComparison.OrdinalIgnoreCase)
    End Function

    Public Shared Function DedupeKey(ByVal sessionId As String, ByVal companyId As Integer, ByVal bannerId As Integer) As String
        Return If(sessionId, String.Empty) & "|" & companyId.ToString(CultureInfo.InvariantCulture) & "|" & bannerId.ToString(CultureInfo.InvariantCulture)
    End Function
End Class

' Doppioni: lo stesso banner della stessa sessione e azienda conta una volta ogni 30 minuti (scadenza assoluta). A memoria
' piena, dopo aver tolto gli scaduti, il click non conta: meglio un conteggio basso che una memoria senza limite.
Public NotInheritable Class StorefrontBannerClickDedupe
    Private ReadOnly _entries As New ConcurrentDictionary(Of String, DateTime)(StringComparer.Ordinal)
    Private ReadOnly _window As TimeSpan
    Private ReadOnly _capacity As Integer

    Public Sub New(ByVal window As TimeSpan, ByVal capacity As Integer)
        _window = window
        _capacity = capacity
    End Sub

    Public Function TryClaim(ByVal key As String, ByVal nowUtc As DateTime) As Boolean
        Dim claimedAt As DateTime
        If _entries.TryGetValue(key, claimedAt) Then
            If nowUtc - claimedAt < _window Then Return False
            Return _entries.TryUpdate(key, nowUtc, claimedAt)
        End If
        If _entries.Count >= _capacity Then
            RemoveExpired(nowUtc)
            If _entries.Count >= _capacity Then Return False
        End If
        Return _entries.TryAdd(key, nowUtc)
    End Function

    ' La routine non ha registrato il click: la sessione puo riprovare.
    Public Sub Release(ByVal key As String)
        Dim ignored As DateTime
        _entries.TryRemove(key, ignored)
    End Sub

    Private Sub RemoveExpired(ByVal nowUtc As DateTime)
        For Each entry As KeyValuePair(Of String, DateTime) In _entries
            If nowUtc - entry.Value >= _window Then
                Dim ignored As DateTime
                _entries.TryRemove(entry.Key, ignored)
            End If
        Next
    End Sub
End Class

' Registro: lo stesso errore (tipo e numero) una volta ogni dieci minuti.
Public NotInheritable Class StorefrontBannerClickLogGate
    Private ReadOnly _last As New ConcurrentDictionary(Of String, DateTime)(StringComparer.Ordinal)
    Private ReadOnly _interval As TimeSpan

    Public Sub New(ByVal interval As TimeSpan)
        _interval = interval
    End Sub

    Public Function ShouldLog(ByVal key As String, ByVal nowUtc As DateTime) As Boolean
        Dim previous As DateTime
        If _last.TryGetValue(key, previous) Then
            If nowUtc - previous < _interval Then Return False
            Return _last.TryUpdate(key, nowUtc, previous)
        End If
        If _last.Count >= 256 Then Return False
        Return _last.TryAdd(key, nowUtc)
    End Function
End Class
