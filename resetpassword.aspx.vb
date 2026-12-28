Partial Class resetpassword
    Inherits System.Web.UI.Page

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        If Not IsPostBack Then
            LoadResetState()
        End If
    End Sub

    Protected Sub btnReset_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnReset.Click
        lblMessage.Text = ""
        lblSuccess.Text = ""

        Page.Validate()
        If Not Page.IsValid Then
            ShowForm()
            Exit Sub
        End If

        Dim message As String = ""
        If PasswordResetTokenService.CompleteReset(CurrentToken(), Convert.ToString(tbPasswordNuova.Text), Convert.ToString(tbPasswordConferma.Text), message, CurrentCompanyId()) Then
            tbPasswordNuova.Text = ""
            tbPasswordConferma.Text = ""
            pnlResetForm.Visible = False
            pnlInvalid.Visible = False
            pnlSuccess.Visible = True
            lblSuccess.Text = message
        Else
            If IsInvalidTokenMessage(message) Then
                ShowInvalid()
            Else
                ShowForm()
                lblMessage.Text = message
            End If
        End If
    End Sub

    Private Sub LoadResetState()
        Dim token As String = CurrentToken()
        If String.IsNullOrWhiteSpace(token) Then
            ShowInvalid()
            Exit Sub
        End If

        Dim info As PasswordResetTokenInfo = Nothing
        If PasswordResetTokenService.TryValidateToken(token, info, CurrentCompanyId()) Then
            If info.IsInvite Then ShowInviteTexts()
            If info.IsTemporary Then ShowTemporaryTexts()
            ShowForm()
        Else
            ShowInvalid()
        End If
    End Sub

    Private Function CurrentToken() As String
        Dim rawToken As String = Nothing
        If Request IsNot Nothing AndAlso Request.QueryString IsNot Nothing Then
            rawToken = Request.QueryString("token")
        End If

        If String.IsNullOrWhiteSpace(rawToken) Then Return ""
        Return rawToken.Trim()
    End Function

    ' UTENTI-INVITO-ACCESSO-1A: chi arriva da un invito non sta "reimpostando" niente. I testi restano nel ViewState dopo l'invio del modulo.
    Private Sub ShowInviteTexts()
        litTitle.Text = "Scegli la password"
        litIntro.Text = "Scegli la password per entrare nel sito con il nome utente scritto nell'invito."
        btnReset.Text = "Salva la password"
    End Sub

    ' SITE-TEMPORARY-PASSWORD-1A: chi ha usato la password provvisoria deve sceglierne una sua prima di entrare.
    Private Sub ShowTemporaryTexts()
        litTitle.Text = "Scegli la tua password"
        litIntro.Text = "La password provvisoria era giusta e non serve più. Adesso scegline una tua: la userai da ora in poi con il tuo nome utente."
        btnReset.Text = "Salva la password"
    End Sub

    ' L'azienda e quella del sito aperto, mai dalla richiesta.
    Private Function CurrentCompanyId() As Integer
        Return StorefrontCommercialIsolationPolicy.PositiveInteger(Session("AziendaID"))
    End Function

    Private Sub ShowForm()
        pnlInvalid.Visible = False
        pnlSuccess.Visible = False
        pnlResetForm.Visible = True
    End Sub

    Private Sub ShowInvalid()
        pnlResetForm.Visible = False
        pnlSuccess.Visible = False
        pnlInvalid.Visible = True
    End Sub

    Private Function IsInvalidTokenMessage(ByVal message As String) As Boolean
        Return Convert.ToString(message).IndexOf("link di reset", StringComparison.OrdinalIgnoreCase) >= 0
    End Function
End Class
