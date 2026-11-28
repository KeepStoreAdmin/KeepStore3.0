Imports System
Imports System.Globalization
Imports System.Text.RegularExpressions
Imports System.Web

' KeepStoreSecurity
' - Output encoding helpers
' - Parsing/sanitization helpers for querystring/session
' - Response hardening (headers) + HTTPS enforcement
'
' Nota: le policy (CSP, cache, ecc.) sono volutamente "incrementali" per ridurre il rischio di breaking change.

Public Module KeepStoreSecurity

    ' -----------------------------
    ' Response hardening
    ' -----------------------------

    Public Sub AddSecurityHeaders(resp As HttpResponse)
        If resp Is Nothing Then Return

        SafeSetHeader(resp, "X-Frame-Options", "SAMEORIGIN")
        SafeSetHeader(resp, "X-Content-Type-Options", "nosniff")
        SafeSetHeader(resp, "Referrer-Policy", KeepStoreContentSecurityPolicy.ReferrerPolicyFor(CurrentAppRelativePath()))
        SafeSetHeader(resp, "Permissions-Policy", "geolocation=(), microphone=(), camera=()")

        ' CSP "compatibile" (per template legacy): molto permissiva, ma aggiunge frame-ancestors.
        SafeSetHeader(resp, "Content-Security-Policy", KeepStoreContentSecurityPolicy.Strict())

        SafeSetHeader(resp, "Cross-Origin-Opener-Policy", "same-origin")
        SafeSetHeader(resp, "Cross-Origin-Resource-Policy", "same-origin")

        ' No-store sulle pagine autenticate (wishlist/rettifiche tipicamente lo sono)
        Dim ctx = HttpContext.Current
        Dim isAuth As Boolean = False
        If ctx IsNot Nothing AndAlso ctx.Request IsNot Nothing Then
            isAuth = ctx.Request.IsAuthenticated
        End If

        If isAuth Then
            resp.Cache.SetCacheability(HttpCacheability.NoCache)
            resp.Cache.SetNoStore()
            resp.Cache.SetRevalidation(HttpCacheRevalidation.AllCaches)
        End If
    End Sub

    Public Sub RequireHttps(req As HttpRequest, resp As HttpResponse, Optional enableHsts As Boolean = True)
        If req Is Nothing OrElse resp Is Nothing Then Return

        Dim isHttps As Boolean = req.IsSecureConnection

        ' Supporto proxy / load balancer
        Dim xfproto As String = req.Headers("X-Forwarded-Proto")
        If Not String.IsNullOrEmpty(xfproto) Then
            isHttps = xfproto.Equals("https", StringComparison.OrdinalIgnoreCase)
        End If

        If Not isHttps AndAlso Not req.IsLocal Then
            Dim url = req.Url
            Dim builder As New UriBuilder(url)
            builder.Scheme = Uri.UriSchemeHttps
            builder.Port = -1
            Dim target As String = builder.Uri.ToString()

            Try
                resp.Clear()
            Catch
            End Try

            Dim method As String = Convert.ToString(req.HttpMethod)
            If method.Equals("POST", StringComparison.OrdinalIgnoreCase) Then
                resp.StatusCode = 303
                resp.StatusDescription = "See Other"
            Else
                resp.StatusCode = 301
                resp.StatusDescription = "Moved Permanently"
            End If

            resp.RedirectLocation = target
            SafeSetHeader(resp, "Location", target)

            Try
                resp.SuppressContent = True
            Catch
            End Try

            Try
                resp.TrySkipIisCustomErrors = True
            Catch
            End Try

            Dim ctx As HttpContext = HttpContext.Current
            If ctx IsNot Nothing AndAlso ctx.ApplicationInstance IsNot Nothing Then
                ctx.ApplicationInstance.CompleteRequest()
            End If
            Return
        End If

        If enableHsts AndAlso isHttps Then
            SafeSetHeader(resp, "Strict-Transport-Security", "max-age=31536000; includeSubDomains")
        End If
    End Sub

    ' Solo per la pagina che emette lo snippet di Recensioni dei clienti su Google (GCR-OPTIN-1A): sostituisce la CSP con quella che consente, in piu, lo script e la finestra
    ' di Google. Va chiamata dopo OnPreInit (che reimposta le intestazioni) e solo con uno snippet costruito; sempre Remove+Add, una sola intestazione.
    Public Sub AllowGoogleCustomerReviews(resp As HttpResponse)
        If resp Is Nothing Then Return
        SafeSetHeader(resp, "Content-Security-Policy", KeepStoreContentSecurityPolicy.WithGoogleCustomerReviews())
        ' META-PIXEL-1C: il master ricompone la CSP nel Render con i bit di tutti i terzi: senza questa nota cancellerebbe quella del sondaggio sulle stesse pagine.
        Try
            If HttpContext.Current IsNot Nothing Then HttpContext.Current.Items(GoogleSurveyItemsKey) = True
        Catch
        End Try
    End Sub

    Public Const GoogleSurveyItemsKey As String = "KeepStore:Csp:GoogleSurvey"

    Public Function IsGoogleSurveyRequested(context As HttpContext) As Boolean
        Try
            Return context IsNot Nothing AndAlso context.Items(GoogleSurveyItemsKey) IsNot Nothing AndAlso CBool(context.Items(GoogleSurveyItemsKey))
        Catch
            Return False
        End Try
    End Function

    ' Terzi sulla stessa pagina (GCR-BADGE-1A, META-PIXEL-1A), chiamata dal solo Page.master nel Render: UNA sola chiamata con i bit di tutti i terzi che la pagina usa
    ' (KeepStoreContentSecurityPolicy.Compose), perche SafeSetHeader sostituisce l'intestazione e due chiamate si cancellerebbero. Allarga la CSP SOLO se la risposta ne ha gia una
    ' (dove il modulo non la imposta non si aggiunge una policy stretta a un sito che non l'ha) e SOLO se dopo la sostituzione l'intestazione e una sola e identica alla attesa:
    ' il ripiego AppendHeader di SafeSetHeader potrebbe lasciarne due, il browser le applicherebbe entrambe e il terzo resterebbe bloccato senza errori. False = nessuno snippet.
    Public Function AllowThirdParty(resp As HttpResponse, flags As Integer) As Boolean
        Try
            If resp Is Nothing Then Return False
            If String.IsNullOrEmpty(resp.Headers("Content-Security-Policy")) Then Return False
            Dim wanted As String = KeepStoreContentSecurityPolicy.Compose(flags)
            SafeSetHeader(resp, "Content-Security-Policy", wanted)
            Dim values As String() = resp.Headers.GetValues("Content-Security-Policy")
            Return values IsNot Nothing AndAlso values.Length = 1 AndAlso values(0) = wanted
        Catch
            Return False
        End Try
    End Function

    Public Function HasContentSecurityPolicy(resp As HttpResponse) As Boolean
        Try
            Return resp IsNot Nothing AndAlso Not String.IsNullOrEmpty(resp.Headers("Content-Security-Policy"))
        Catch
            Return False
        End Try
    End Function

    Private Function CurrentAppRelativePath() As String
        Try
            Return HttpContext.Current.Request.AppRelativeCurrentExecutionFilePath
        Catch
            Return String.Empty
        End Try
    End Function

    Private Sub SafeSetHeader(resp As HttpResponse, name As String, value As String)
        Try
            resp.Headers.Remove(name)
            resp.Headers.Add(name, value)
        Catch
            Try
                resp.AppendHeader(name, value)
            Catch
                ' ignore
            End Try
        End Try
    End Sub

    ' -----------------------------
    ' Output encoding
    ' -----------------------------

    Public Function Html(value As Object) As String
        Return HttpUtility.HtmlEncode(Convert.ToString(value))
    End Function

    Public Function HtmlAttr(value As Object) As String
        Return HttpUtility.HtmlAttributeEncode(Convert.ToString(value))
    End Function

    Public Function Url(value As Object) As String
        Return HttpUtility.UrlEncode(Convert.ToString(value))
    End Function

    ' Alias legacy: molti .aspx usano H / HA / U direttamente.
    Public Function H(value As Object) As String
        Return Html(value)
    End Function

    Public Function HA(value As Object) As String
        Return HtmlAttr(value)
    End Function

    Public Function U(value As Object) As String
        Return Url(value)
    End Function

    Public Function Js(value As Object) As String
        Dim s As String = Convert.ToString(value)
        If s Is Nothing Then Return ""

        s = s.Replace("\\", "\\\\").Replace("'", "\\'").Replace("""", "\\""")
        s = s.Replace(vbCrLf, "\n").Replace(vbCr, "\n").Replace(vbLf, "\n")
        Return s
    End Function

    ' -----------------------------
    ' Parsing / sanitizzazione
    ' -----------------------------

    Public Function ParseInt(value As Object, Optional defaultValue As Integer = 0) As Integer
        If value Is Nothing Then Return defaultValue
        Dim s As String = Convert.ToString(value)
        If String.IsNullOrWhiteSpace(s) Then Return defaultValue

        Dim n As Integer
        If Integer.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, n) Then Return n
        Return defaultValue
    End Function

    Public Function SqlCleanInt(value As Object, Optional defaultValue As Integer = 0) As Integer
        Return ParseInt(value, defaultValue)
    End Function

    Public Function SqlCleanDecimal(value As Object, Optional defaultValue As Decimal = 0D) As Decimal
        If value Is Nothing Then Return defaultValue

        Try
            If TypeOf value Is Decimal OrElse TypeOf value Is Double OrElse TypeOf value Is Single OrElse
               TypeOf value Is Integer OrElse TypeOf value Is Long OrElse TypeOf value Is Short Then
                Return Convert.ToDecimal(value, CultureInfo.InvariantCulture)
            End If
        Catch
        End Try

        Dim s As String = Convert.ToString(value)
        If String.IsNullOrWhiteSpace(s) Then Return defaultValue

        s = s.Trim().Replace("€", "").Replace(" ", "")

        Dim dec As Decimal
        Dim normalized As String = NormalizeDecimalString(s)
        If Decimal.TryParse(normalized, NumberStyles.Any, CultureInfo.InvariantCulture, dec) Then Return dec
        If Decimal.TryParse(s, NumberStyles.Any, CultureInfo.GetCultureInfo("it-IT"), dec) Then Return dec
        If Decimal.TryParse(s, NumberStyles.Any, CultureInfo.InvariantCulture, dec) Then Return dec

        Return defaultValue
    End Function

    Private Function NormalizeDecimalString(value As String) As String
        Dim s As String = StripMoneyText(value)
        If String.IsNullOrWhiteSpace(s) Then Return ""

        Dim comma As Integer = s.LastIndexOf(","c)
        Dim dot As Integer = s.LastIndexOf("."c)

        If comma >= 0 AndAlso dot >= 0 Then
            If comma > dot Then
                s = s.Replace(".", "").Replace(","c, "."c)
            Else
                s = s.Replace(",", "")
            End If
        ElseIf dot >= 0 Then
            s = NormalizeSingleSeparator(s, "."c)
        ElseIf comma >= 0 Then
            s = NormalizeSingleSeparator(s, ","c)
        End If

        Return s
    End Function

    Private Function StripMoneyText(value As String) As String
        Dim s As String = Convert.ToString(value)
        If String.IsNullOrWhiteSpace(s) Then Return ""

        s = s.Trim()
        s = s.Replace(ChrW(8364), "")
        s = s.Replace(ChrW(226) & ChrW(8218) & ChrW(172), "")
        s = s.Replace("&euro;", "").Replace("&#8364;", "")
        s = s.Replace("EUR", "").Replace("eur", "").Replace("Euro", "").Replace("euro", "")
        s = s.Replace(ChrW(8722), "-")
        s = s.Replace(ChrW(160), "").Replace(ChrW(8239), "")
        s = s.Replace(" ", "").Replace("'", "")

        Return s
    End Function

    Private Function NormalizeSingleSeparator(value As String, separator As Char) As String
        Dim parts() As String = value.Split(separator)
        If parts.Length <= 1 Then Return value

        Dim last As String = parts(parts.Length - 1)

        If parts.Length > 2 Then
            If last.Length > 0 AndAlso last.Length <= 2 Then
                Return JoinAllButLast(parts) & "." & last
            End If

            Return String.Join("", parts)
        End If

        If last.Length = 3 Then
            Return parts(0) & last
        End If

        If separator = ","c Then
            Return parts(0) & "." & last
        End If

        Return value
    End Function

    Private Function JoinAllButLast(parts() As String) As String
        Dim output As String = ""
        For i As Integer = 0 To parts.Length - 2
            output &= parts(i)
        Next
        Return output
    End Function

    Public Function SafeCsvIds(csv As String) As String
        If String.IsNullOrWhiteSpace(csv) Then Return ""

        Dim parts = csv.Split(","c)
        Dim clean As New System.Collections.Generic.List(Of String)()

        For Each p In parts
            Dim n As Integer
            If Integer.TryParse(p.Trim(), n) Then
                clean.Add(n.ToString(CultureInfo.InvariantCulture))
            End If
        Next

        Return String.Join(",", clean)
    End Function

    Public Function SqlEscapeLike(value As String) As String
        If value Is Nothing Then Return ""
        Return Regex.Replace(value, "([\[\]%_])", "[$1]")
    End Function

End Module
