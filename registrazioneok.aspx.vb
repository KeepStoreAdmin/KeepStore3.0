
Partial Class registrazioneok
    Inherits System.Web.UI.Page

    Private _isCouponConfirmation As Boolean
    Private _returnsToLogin As Boolean
    Private _confirmationTargetUrl As String = "Default.aspx"
    ' SITE-SALES-MODE-1A: il negozio abilita agli ordini dopo aver visto la registrazione. Si dice una volta, con il tempo di leggerlo.
    Protected AwaitingApproval As Boolean = False

    Protected ReadOnly Property RedirectSeconds As Integer
        Get
            Return If(AwaitingApproval, 12, 2)
        End Get
    End Property

    Protected ReadOnly Property ConfirmationTargetUrl As String
        Get
            Return _confirmationTargetUrl
        End Get
    End Property

    Protected ReadOnly Property ConfirmationActionText As String
        Get
            Return If(_isCouponConfirmation OrElse _returnsToLogin, "Vai al login", "Vai allo shop")
        End Get
    End Property

    Protected ReadOnly Property ConfirmationRedirectMessage As String
        Get
            Return If(_isCouponConfirmation OrElse _returnsToLogin,
                      "Tra pochi secondi verrai reindirizzato al login per accedere.",
                      "Tra pochi secondi verrai reindirizzato allo shop.")
        End Get
    End Property

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        ' Page.master nests a placeholder in the title; Coupon.master uses plain text.
        For Each control As System.Web.UI.Control In Page.Header.Controls
            Dim title As System.Web.UI.HtmlControls.HtmlTitle = TryCast(control, System.Web.UI.HtmlControls.HtmlTitle)
            If title IsNot Nothing Then title.Controls.Clear()
        Next
        Page.Title = "Registrazione completata"
        AwaitingApproval = Object.Equals(Session("RegistrationAwaitingApproval"), True)
        Session.Remove("RegistrationAwaitingApproval")

        If _isCouponConfirmation Then
            Dim safeReturnUrl As String = String.Empty
            Dim redirectValues() As String = Request.QueryString.GetValues("redirect")
            If redirectValues IsNot Nothing AndAlso redirectValues.Length = 1 AndAlso
               Request.QueryString.GetValues("ReturnUrl") Is Nothing Then
                safeReturnUrl = PostLoginReturnUrlPolicy.NormalizeReturnUrl(Context, redirectValues(0))
            End If

            _confirmationTargetUrl = PostLoginReturnUrlPolicy.BuildLoginUrl(Context, safeReturnUrl)
        Else
            _confirmationTargetUrl = ResolveUrl("~/Default.aspx")
            ' SITE-HIDDEN-PRICES-1A: prezzi visibili solo dopo l'accesso: si torna ad accedere, e poi all'articolo da cui si era partiti.
            If KeepStorePriceVisibility.HiddenForVisitor(Context) Then
                _returnsToLogin = True
                Dim wantedValues() As String = Request.QueryString.GetValues("redirect")
                Dim wanted As String = If(wantedValues IsNot Nothing AndAlso wantedValues.Length = 1, wantedValues(0), String.Empty)
                _confirmationTargetUrl = PostLoginReturnUrlPolicy.BuildLoginUrl(Context, wanted)
            End If
        End If
    End Sub

    Protected Sub Page_PreInit(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreInit
        Dim stateValues() As String = Request.QueryString.GetValues("state")
        _isCouponConfirmation = stateValues IsNot Nothing AndAlso stateValues.Length = 1 AndAlso
                                String.Equals(stateValues(0), "coupon", StringComparison.OrdinalIgnoreCase)
        Page.MasterPageFile = If(_isCouponConfirmation, "~/Coupon.master", "~/Page.master")
    End Sub
End Class
