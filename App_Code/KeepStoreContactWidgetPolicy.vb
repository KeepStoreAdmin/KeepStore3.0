Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web

' SOCIAL-CHANNELS-2B. Regole PURE (nessun database, nessuna richiesta) del pulsante di contatto fisso e del canale della scheda articolo,
' dalle righe della maschera "Canali social" del gestionale (social_buttons + social_buttons_rules), provate da Tools/Test-ContactWidget.ps1.
' - Le righe arrivano gia lette per UNA azienda e solo abilitate (enabled=1). Un codice presente due volte esclude il canale: per un recapito
'   la riga sbagliata manderebbe il messaggio a uno sconosciuto (stessa regola di ContactChannelPolicy).
' - Pulsante: regola attiva, almeno telefono o computer, righe show_widget=1 dei soli canali whatsapp, telegram, facebook (chat Messenger), call, email.
' - Scheda: primo canale show_product=1 (button_order, id) fra whatsapp ed email, gli unici che portano il testo dell'articolo; non dipende dal pulsante.
' - Ogni valore e validato e l'indirizzo e ricostruito; ogni testo che entra nell'HTML e codificato.
Public NotInheritable Class KeepStoreContactRow
    Public ReadOnly Id As Integer
    Public ReadOnly Key As String
    Public ReadOnly Value As String
    Public ReadOnly ShowWidget As Integer
    Public ReadOnly ShowProduct As Integer
    Public ReadOnly Order As Integer
    Public ReadOnly Label As String

    Public Sub New(ByVal id As Integer, ByVal key As String, ByVal value As String, ByVal showWidget As Integer, ByVal showProduct As Integer, ByVal order As Integer, ByVal label As String)
        Me.Id = id
        Me.Key = If(key, String.Empty)
        Me.Value = If(value, String.Empty)
        Me.ShowWidget = showWidget
        Me.ShowProduct = showProduct
        Me.Order = order
        Me.Label = If(label, String.Empty)
    End Sub
End Class

Public NotInheritable Class KeepStoreContactRules
    Public ReadOnly Enabled As Integer
    Public ReadOnly CallToAction As String
    Public ReadOnly ButtonColor As String
    Public ReadOnly Position As String
    Public ReadOnly WelcomeMessage As String
    Public ReadOnly OpeningHours As String
    Public ReadOnly ShowOnMobile As Integer
    Public ReadOnly ShowOnDesktop As Integer

    Public Sub New(ByVal enabled As Integer, ByVal callToAction As String, ByVal buttonColor As String, ByVal position As String, ByVal welcomeMessage As String,
                   ByVal openingHours As String, ByVal showOnMobile As Integer, ByVal showOnDesktop As Integer)
        Me.Enabled = enabled
        Me.CallToAction = If(callToAction, String.Empty)
        Me.ButtonColor = If(buttonColor, String.Empty)
        Me.Position = If(position, String.Empty)
        Me.WelcomeMessage = If(welcomeMessage, String.Empty)
        Me.OpeningHours = If(openingHours, String.Empty)
        Me.ShowOnMobile = showOnMobile
        Me.ShowOnDesktop = showOnDesktop
    End Sub
End Class

' Un canale validato: Target = numero (whatsapp), nome (telegram, facebook), href tel: (call) o indirizzo (email).
Public NotInheritable Class KeepStoreContactItem
    Public ReadOnly Key As String
    Public ReadOnly Label As String
    Public ReadOnly Target As String

    Public Sub New(ByVal key As String, ByVal label As String, ByVal target As String)
        Me.Key = key
        Me.Label = label
        Me.Target = target
    End Sub
End Class

' Cio che il sito mostra per un'azienda. None = niente pulsante e nessun canale per la scheda (esito valido, non un errore).
Public NotInheritable Class KeepStoreContactModel
    Public Shared ReadOnly None As New KeepStoreContactModel(New List(Of KeepStoreContactItem)(), "", "", "right", "", "", True, True, Nothing)

    Public ReadOnly WidgetItems As IList(Of KeepStoreContactItem)
    Public ReadOnly CallToAction As String
    Public ReadOnly OpeningHours As String
    Public ReadOnly Position As String
    Public ReadOnly ButtonColor As String
    Public ReadOnly WelcomeMessage As String
    Public ReadOnly ShowOnMobile As Boolean
    Public ReadOnly ShowOnDesktop As Boolean
    Public ReadOnly ProductChannel As KeepStoreContactItem

    Public Sub New(ByVal widgetItems As IList(Of KeepStoreContactItem), ByVal callToAction As String, ByVal openingHours As String, ByVal position As String,
                   ByVal buttonColor As String, ByVal welcomeMessage As String, ByVal showOnMobile As Boolean, ByVal showOnDesktop As Boolean,
                   ByVal productChannel As KeepStoreContactItem)
        Me.WidgetItems = New System.Collections.ObjectModel.ReadOnlyCollection(Of KeepStoreContactItem)(New List(Of KeepStoreContactItem)(widgetItems))
        Me.CallToAction = callToAction
        Me.OpeningHours = openingHours
        Me.Position = position
        Me.ButtonColor = buttonColor
        Me.WelcomeMessage = welcomeMessage
        Me.ShowOnMobile = showOnMobile
        Me.ShowOnDesktop = showOnDesktop
        Me.ProductChannel = productChannel
    End Sub

    ' Il collegamento singolo di oggi basta solo per un unico canale WhatsApp senza orari; ogni altro caso usa il pannello.
    Public ReadOnly Property IsSingleWhatsApp As Boolean
        Get
            Return WidgetItems.Count = 1 AndAlso WidgetItems(0).Key = "whatsapp" AndAlso OpeningHours.Length = 0
        End Get
    End Property
End Class

Public NotInheritable Class KeepStoreContactWidgetPolicy
    Private Const MaxCallToActionLength As Integer = 80
    Private Const MaxHoursLength As Integer = 120
    Private Const MaxLabelLength As Integer = 60
    Private Const MaxWelcomeLength As Integer = 255
    Public Const DefaultColor As String = "#128C7E"
    Private Shared ReadOnly ColorPattern As New Regex("^#[0-9A-Fa-f]{6}\z", RegexOptions.CultureInvariant)

    Private Sub New()
    End Sub

    ' Canali del pulsante, nell'ordine della specifica (docs/KEEPSTORE_SOCIAL_CHANNELS_GESTIONALE_ENZO.md, sezione 6), con il nome mostrato.
    Public Shared Function WidgetChannelKeys() As String()
        Return New String() {"whatsapp", "telegram", "facebook", "call", "email"}
    End Function

    Public Shared Function ChannelName(ByVal key As String) As String
        Select Case key
            Case "whatsapp" : Return "WhatsApp"
            Case "telegram" : Return "Telegram"
            Case "facebook" : Return "Messenger"
            Case "call" : Return "Telefono"
            Case "email" : Return "E-mail"
            Case Else : Return String.Empty
        End Select
    End Function

    ' Valore della riga -> destinazione validata; vuoto = canale non utilizzabile.
    Public Shared Function NormalizeTarget(ByVal key As String, ByVal value As String) As String
        Select Case key
            Case "whatsapp" : Return KeepStoreShareLinks.NormalizeWhatsAppNumber(value)
            Case "telegram" : Return KeepStoreFooterSocialPolicy.ProfileName("telegram", value)
            Case "facebook" : Return KeepStoreFooterSocialPolicy.ProfileName("facebook", value)
            Case "call" : Return KeepStoreContactLinks.BuildTelHref(value)
            Case "email"
                Dim href As String = KeepStoreContactLinks.BuildMailtoHref(value)
                If href.Length = 0 Then Return String.Empty
                Return href.Substring("mailto:".Length)
            Case Else : Return String.Empty
        End Select
    End Function

    Public Shared Function Build(ByVal rows As IList(Of KeepStoreContactRow), ByVal rules As KeepStoreContactRules) As KeepStoreContactModel
        Dim ordered As New List(Of KeepStoreContactRow)()
        Dim counts As New Dictionary(Of String, Integer)(StringComparer.Ordinal)
        If rows IsNot Nothing Then
            For Each row As KeepStoreContactRow In rows
                If row Is Nothing Then Continue For
                ordered.Add(row)
                Dim k As String = row.Key.Trim().ToLowerInvariant()
                counts(k) = If(counts.ContainsKey(k), counts(k), 0) + 1
            Next
        End If
        ordered.Sort(Function(a As KeepStoreContactRow, b As KeepStoreContactRow) As Integer
                         Dim byOrder As Integer = a.Order.CompareTo(b.Order)
                         If byOrder <> 0 Then Return byOrder
                         Return a.Id.CompareTo(b.Id)
                     End Function)

        Dim widgetOn As Boolean = rules IsNot Nothing AndAlso rules.Enabled = 1 AndAlso (rules.ShowOnMobile = 1 OrElse rules.ShowOnDesktop = 1)
        Dim items As New List(Of KeepStoreContactItem)()
        Dim product As KeepStoreContactItem = Nothing
        For Each row As KeepStoreContactRow In ordered
            Dim key As String = row.Key.Trim().ToLowerInvariant()
            If counts(key) <> 1 Then Continue For
            If Array.IndexOf(WidgetChannelKeys(), key) < 0 Then Continue For
            Dim target As String = NormalizeTarget(key, row.Value)
            If target.Length = 0 Then Continue For
            Dim item As New KeepStoreContactItem(key, CleanLabel(row.Label, ChannelName(key)), target)
            If widgetOn AndAlso row.ShowWidget = 1 Then items.Add(item)
            If product Is Nothing AndAlso row.ShowProduct = 1 AndAlso (key = "whatsapp" OrElse key = "email") Then product = item
        Next

        If Not widgetOn Then Return New KeepStoreContactModel(New List(Of KeepStoreContactItem)(), "", "", "right", "", "", True, True, product)
        Return New KeepStoreContactModel(items, OneLine(rules.CallToAction, MaxCallToActionLength), OneLine(rules.OpeningHours, MaxHoursLength),
                                         If(String.Equals(rules.Position.Trim(), "left", StringComparison.OrdinalIgnoreCase), "left", "right"),
                                         UsableColor(rules.ButtonColor), OneLine(rules.WelcomeMessage, MaxWelcomeLength),
                                         rules.ShowOnMobile = 1, rules.ShowOnDesktop = 1, product)
    End Function

    ' Database non ancora allineato (errore 1054): il comportamento di oggi, solo WhatsApp, pulsante con la regola e scheda senza.
    Public Shared Function FromLegacy(ByVal channel As ContactChannel) As KeepStoreContactModel
        If channel Is Nothing OrElse channel.WhatsAppNumber.Length = 0 Then Return KeepStoreContactModel.None
        Dim item As New KeepStoreContactItem("whatsapp", "WhatsApp", channel.WhatsAppNumber)
        Dim items As New List(Of KeepStoreContactItem)()
        If channel.WidgetEnabled Then items.Add(item)
        Return New KeepStoreContactModel(items, channel.CallToAction, "", channel.Position, "", "", True, True, item)
    End Function

    ' Colore del cerchio: solo #RRGGBB con contrasto almeno 3:1 con l'icona bianca (elemento non testuale), altrimenti quello predefinito ("").
    Public Shared Function UsableColor(ByVal raw As String) As String
        Dim value As String = If(raw, String.Empty).Trim()
        If Not ColorPattern.IsMatch(value) Then Return String.Empty
        Dim r As Integer = Integer.Parse(value.Substring(1, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture)
        Dim g As Integer = Integer.Parse(value.Substring(3, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture)
        Dim b As Integer = Integer.Parse(value.Substring(5, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture)
        Dim luminance As Double = 0.2126 * Channel(r) + 0.7152 * Channel(g) + 0.0722 * Channel(b)
        If 1.05 / (luminance + 0.05) < 3.0 Then Return String.Empty
        Return value.ToUpperInvariant()
    End Function

    Private Shared Function Channel(ByVal value As Integer) As Double
        Dim c As Double = value / 255.0
        If c <= 0.03928 Then Return c / 12.92
        Return Math.Pow((c + 0.055) / 1.055, 2.4)
    End Function

    Private Shared Function OneLine(ByVal value As String, ByVal maxLength As Integer) As String
        Dim sb As New StringBuilder()
        For Each c As Char In If(value, String.Empty)
            sb.Append(If(Char.IsControl(c), " "c, c))
        Next
        Dim text As String = Regex.Replace(sb.ToString(), "\s+", " ").Trim()
        If text.Length > maxLength Then text = text.Substring(0, maxLength).TrimEnd()
        Return text
    End Function

    Private Shared Function CleanLabel(ByVal label As String, ByVal fallback As String) As String
        Dim text As String = OneLine(label, MaxLabelLength)
        Return If(text.Length > 0, text, fallback)
    End Function

    ' Indirizzo del canale nel pulsante. WhatsApp porta il messaggio iniziale (vuoto = quello di oggi con il nome del sito).
    Public Shared Function WidgetHref(ByVal item As KeepStoreContactItem, ByVal welcomeMessage As String, ByVal siteHost As String) As String
        If item Is Nothing Then Return String.Empty
        Select Case item.Key
            Case "whatsapp"
                Dim text As String = If(If(welcomeMessage, String.Empty).Length > 0, welcomeMessage, KeepStoreShareLinks.SiteContactMessage(siteHost))
                Return KeepStoreShareLinks.WhatsAppChatUrl(item.Target, text)
            Case "telegram" : Return "https://t.me/" & item.Target
            Case "facebook" : Return "https://m.me/" & item.Target
            Case "call" : Return item.Target
            Case "email" : Return KeepStoreShareLinks.MailShareHref(item.Target, KeepStoreShareLinks.SiteContactMessage(siteHost), "")
            Case Else : Return String.Empty
        End Select
    End Function

    Public Shared Function IconName(ByVal key As String) As String
        Select Case key
            Case "whatsapp" : Return "whatsapp"
            Case "telegram" : Return "telegram"
            Case "facebook" : Return "messenger"
            Case "call" : Return "phone"
            Case "email" : Return "email"
            Case Else : Return String.Empty
        End Select
    End Function

    ' Classi comuni ai due aspetti: posizione e visibilita su telefono / computer.
    Public Shared Function ExtraClasses(ByVal model As KeepStoreContactModel) As String
        If model Is Nothing Then Return String.Empty
        Dim sb As New StringBuilder()
        If model.Position = "left" Then sb.Append(" ks-wa-contact--left")
        If Not model.ShowOnMobile Then sb.Append(" ks-contact--hide-mobile")
        If Not model.ShowOnDesktop Then sb.Append(" ks-contact--hide-desktop")
        If model.ButtonColor.Length > 0 Then sb.Append(" ks-contact--colored")
        Return sb.ToString()
    End Function

    Public Shared Function ColorStyle(ByVal model As KeepStoreContactModel) As String
        If model Is Nothing OrElse model.ButtonColor.Length = 0 Then Return String.Empty
        Return "--ks-contact-color:" & model.ButtonColor
    End Function

    ' Chiusura del pannello con Esc (il focus torna sul cerchio) e con un clic fuori. Senza script il pannello si apre e si chiude dal cerchio.
    Public Const MenuScript As String =
        "<script>(function(){var m=document.querySelector('[data-ks-contact-menu]');if(!m){return;}" &
        "document.addEventListener('keydown',function(e){if(m.open&&(e.key==='Escape'||e.key==='Esc')){m.open=false;var s=m.querySelector('summary');if(s){s.focus();}}});" &
        "document.addEventListener('click',function(e){if(m.open&&!m.contains(e.target)){m.open=false;}});})();</script>"

    ' Pannello (piu canali, canale diverso da WhatsApp o orari presenti): details/summary, funziona senza script. Vuoto = nessun canale.
    Public Shared Function MenuHtml(ByVal model As KeepStoreContactModel, ByVal siteHost As String) As String
        If model Is Nothing OrElse model.WidgetItems.Count = 0 Then Return String.Empty
        Dim title As String = If(model.CallToAction.Length > 0, model.CallToAction, "Scrivici")
        Dim list As New StringBuilder()
        For Each item As KeepStoreContactItem In model.WidgetItems
            Dim href As String = WidgetHref(item, model.WelcomeMessage, siteHost)
            If href.Length = 0 Then Continue For
            Dim external As Boolean = href.StartsWith("https://", StringComparison.Ordinal)
            list.Append("<li><a class=""ks-contact-menu__link"" href=""").Append(HttpUtility.HtmlAttributeEncode(href)).Append("""")
            If external Then list.Append(" target=""_blank"" rel=""noopener noreferrer""")
            list.Append("><span class=""ks-contact-icon ks-contact-icon--").Append(IconName(item.Key)).Append(""" aria-hidden=""true""></span><span>")
            list.Append(HttpUtility.HtmlEncode(item.Label)).Append("</span></a></li>")
        Next
        If list.Length = 0 Then Return String.Empty

        Dim sb As New StringBuilder()
        sb.Append("<details class=""ks-wa-contact ks-contact-menu").Append(ExtraClasses(model)).Append("""")
        Dim style As String = ColorStyle(model)
        If style.Length > 0 Then sb.Append(" style=""").Append(HttpUtility.HtmlAttributeEncode(style)).Append("""")
        sb.Append(" data-ks-contact-menu>")
        sb.Append("<summary class=""ks-contact-menu__toggle""><span class=""ks-contact-icon ks-contact-icon--chat"" aria-hidden=""true""></span>")
        sb.Append("<span class=""visually-hidden"">").Append(HttpUtility.HtmlEncode(title)).Append("</span></summary>")
        sb.Append("<div class=""ks-contact-menu__panel""><p class=""ks-contact-menu__title"">").Append(HttpUtility.HtmlEncode(title)).Append("</p>")
        If model.OpeningHours.Length > 0 Then sb.Append("<p class=""ks-contact-menu__hours"">").Append(HttpUtility.HtmlEncode(model.OpeningHours)).Append("</p>")
        sb.Append("<ul class=""ks-contact-menu__list"">").Append(list.ToString()).Append("</ul></div></details>")
        Return sb.ToString()
    End Function
End Class
