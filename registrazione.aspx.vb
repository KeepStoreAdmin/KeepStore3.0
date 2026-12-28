Imports MySql.Data.MySqlClient
Imports System.Collections.Generic
Imports System.Data
Imports CityRegistry.CityRegistrySoapClient

Partial Class registrazione
    Inherits System.Web.UI.Page

    Private Const MinPasswordLength As Integer = 8
    Private Const MaxPasswordLength As Integer = 25

    Dim conn As New MySqlConnection
    Dim cmd As New MySqlCommand
    Dim strSql As String = ""
    ' AUTH-EMAIL-UNIQUE-1A: blocco dell'azienda tenuto da questa richiesta durante controlli e scrittura dell'account
    Private registrationLockCompanyId As Integer = 0
    Private registrationLockHeld As Boolean = False

    Private Sub ReleaseRegistrationLock()
        If Not registrationLockHeld Then Return
        registrationLockHeld = False
        KeepStoreEmailUniqueness.ReleaseCompanyLock(conn, registrationLockCompanyId)
    End Sub
    ' NEWSLETTER-WEB-1B: azienda ed e-mail scritte da Newutenti in questa richiesta
    Private registeredCompanyId As Integer = 0
    Private registeredEmail As String = ""
    Private shopNoticeSent As Boolean = False
    Private registeredLoginId As Integer = 0
	Dim cityRegistry As New CityRegistry.CityRegistrySoapClient
	
	Enum Panel
		Fatturazione
        Spedizione
        Accesso
		FatturaElettronica
    End Enum
	
	public pagetype As String = ""
	public regexCFPrivato As String = "^[A-Za-z]{6}[0-9]{2}[A-Za-z]{1}[0-9]{2}[A-Za-z]{1}[0-9]{3}[A-Za-z]{1}$"
	public regexCFAzienda As String = "^[A-Za-z0-9]{11,16}$"
	
    Sub scegliNascita(ByVal sender As Object, ByVal e As EventArgs) Handles rboNatiEstero.CheckedChanged, rboNatiItalia.CheckedChanged

        If (rboNatiItalia.Checked) Then

            pnlNatiItalia.Visible = True
            pnlNatiEstero.Visible = False
            covProvinciaNascita.Enabled = True
            covComuneNascita.Enabled = True
            covStatoNascita.Enabled = False
            Me.lista_comuni.Visible = True

        Else ' rboNatiEstero.Checked

            pnlNatiEstero.Visible = True
            pnlNatiItalia.Visible = False
            covStatoNascita.Enabled = True
            covProvinciaNascita.Enabled = False
            covComuneNascita.Enabled = False
            Me.lista_comuni.Visible = False
        End If
    End Sub

    Sub scegliComuniNascita(ByVal sender As Object, ByVal e As EventArgs)
        covComuneNascita.Enabled = False
        ComuniNascitaSqlDataSource.SelectCommand = "SELECT Comune, Codice_Comune, Provincia FROM(cf_comuni) WHERE (Provincia = ?provincia)"
        ComuniNascitaSqlDataSource.SelectParameters.Add("?provincia", ddlProvinciaNascita.Text)
    End Sub


    Function calcolaCodiceFiscale(ByVal nome As String, ByVal cognome As String, ByVal dataDiNascita As String, ByVal sesso As String, ByVal codiceISTAT As String) As String

        Dim mesi As String = "ABCDEHLMPRST" 'lettere x corrispondenza mesi
        Dim alfabeto As String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        Dim codfisc As String = ""

        Dim MATRICECOD(100, 2) As Integer
        'matrice per calcolare il carattere di controllo
        'il primo indice è il codice ascii del carattere il secondo indice la posizione pari o dispari
        ' "A"
        MATRICECOD(65, 0) = 1
        MATRICECOD(65, 1) = 0
        ' "B"
        MATRICECOD(66, 0) = 0
        MATRICECOD(66, 1) = 1
        ' "C"
        MATRICECOD(67, 0) = 5
        MATRICECOD(67, 1) = 2
        ' "D"
        MATRICECOD(68, 0) = 7
        MATRICECOD(68, 1) = 3
        ' "E"
        MATRICECOD(69, 0) = 9
        MATRICECOD(69, 1) = 4
        ' "F"
        MATRICECOD(70, 0) = 13
        MATRICECOD(70, 1) = 5
        ' "G"
        MATRICECOD(71, 0) = 15
        MATRICECOD(71, 1) = 6
        ' "H"
        MATRICECOD(72, 0) = 17
        MATRICECOD(72, 1) = 7
        ' "I"
        MATRICECOD(73, 0) = 19
        MATRICECOD(73, 1) = 8
        ' "J"
        MATRICECOD(74, 0) = 21
        MATRICECOD(74, 1) = 9
        ' "K"
        MATRICECOD(75, 0) = 2
        MATRICECOD(75, 1) = 10
        ' "L"
        MATRICECOD(76, 0) = 4
        MATRICECOD(76, 1) = 11
        ' "M"
        MATRICECOD(77, 0) = 18
        MATRICECOD(77, 1) = 12
        ' "N"
        MATRICECOD(78, 0) = 20
        MATRICECOD(78, 1) = 13
        ' "O"
        MATRICECOD(79, 0) = 11
        MATRICECOD(79, 1) = 14
        ' "P"
        MATRICECOD(80, 0) = 3
        MATRICECOD(80, 1) = 15
        ' "Q"
        MATRICECOD(81, 0) = 6
        MATRICECOD(81, 1) = 16
        ' "R"
        MATRICECOD(82, 0) = 8
        MATRICECOD(82, 1) = 17
        ' "S"
        MATRICECOD(83, 0) = 12
        MATRICECOD(83, 1) = 18
        ' "T"
        MATRICECOD(84, 0) = 14
        MATRICECOD(84, 1) = 19
        ' "U"
        MATRICECOD(85, 0) = 16
        MATRICECOD(85, 1) = 20
        ' "V"
        MATRICECOD(86, 0) = 10
        MATRICECOD(86, 1) = 21
        ' "W"
        MATRICECOD(87, 0) = 22
        MATRICECOD(87, 1) = 22
        ' "X"
        MATRICECOD(88, 0) = 25
        MATRICECOD(88, 1) = 23
        ' "Y"
        MATRICECOD(89, 0) = 24
        MATRICECOD(89, 1) = 24
        ' "Z"
        MATRICECOD(90, 0) = 23
        MATRICECOD(90, 1) = 25
        ' "0"
        MATRICECOD(48, 0) = 1
        MATRICECOD(48, 1) = 0
        ' "1"
        MATRICECOD(49, 0) = 0
        MATRICECOD(49, 1) = 1
        ' "2"
        MATRICECOD(50, 0) = 5
        MATRICECOD(50, 1) = 2
        ' "3"
        MATRICECOD(51, 0) = 7
        MATRICECOD(51, 1) = 3
        ' "4"
        MATRICECOD(52, 0) = 9
        MATRICECOD(52, 1) = 4
        ' "5"
        MATRICECOD(53, 0) = 13
        MATRICECOD(53, 1) = 5
        ' "6"
        MATRICECOD(54, 0) = 15
        MATRICECOD(54, 1) = 6
        ' "7"
        MATRICECOD(55, 0) = 17
        MATRICECOD(55, 1) = 7
        ' "8"
        MATRICECOD(56, 0) = 19
        MATRICECOD(56, 1) = 8
        ' "9"
        MATRICECOD(57, 0) = 21
        MATRICECOD(57, 1) = 9

        'converte tutto in maiuscolo
        Dim ccognome As String = cognome.ToUpper()
        Dim cnome As String = nome.ToUpper()
		
        codfisc = calcolaCognome(ccognome.Trim())
        codfisc = codfisc + calcolaNome(cnome.Trim())
		
		if codfisc.Length < 6 then return ""
		
        ' richiede una using Sytem.Globalization;
        Dim dataNascita As DateTime

        Dim itaDate As IFormatProvider = New System.Globalization.CultureInfo("IT-it").DateTimeFormat

        dataNascita = DateTime.Parse(dataDiNascita, itaDate)

        Dim anno As String = dataDiNascita.Substring(8, 2)
        Dim mese As Integer = Int32.Parse(dataDiNascita.Substring(3, 2))
        Dim giorno As Integer = Int32.Parse(dataDiNascita.Substring(0, 2))
        codfisc = codfisc & dataNascita.Year.ToString().Substring(2)
        codfisc = codfisc & mesi(dataNascita.Month - 1)
        If (sesso = "F") Then
            codfisc = codfisc & (dataNascita.Day + 40).ToString()
        Else

            Dim tmpGiorno As String = dataNascita.Day.ToString
            If (tmpGiorno.Length = 1) Then
                tmpGiorno = "0" & tmpGiorno
            End If
            codfisc = codfisc & tmpGiorno
        End If

        codfisc = codfisc & codiceISTAT

        Dim codcontrollo As Integer = 0
        Dim asciicode As Integer = 0

        ' richiede una using System.Text;
        Dim ascii As ASCIIEncoding = New ASCIIEncoding()

        Dim i As Integer
        For i = 0 To 14
            Dim carattere As String = codfisc(i).ToString()
            Dim asciibytes() As Byte = ascii.GetBytes(carattere)
            asciicode = Int32.Parse(asciibytes(0).ToString())
            codcontrollo = codcontrollo + MATRICECOD(asciicode, i Mod 2)
        Next

        codfisc = codfisc & alfabeto(codcontrollo Mod 26)

        Return codfisc

    End Function

    Function calcolaCognome(ByVal cognome As String) As String

        ' restituisce le 3 lettere relative al cognome

        Dim treLettereCognome As String = ""
        Dim VOCALI As String = "AEIOU"
        Dim CONSONANTI As String = "BCDFGHJKLMNPQRSTVWXYZ"

        cognome = stripAccentate(cognome)
        Dim i As Integer = 0
        Dim j As Integer

        Do While ((treLettereCognome.Length < 3) And (i < cognome.Length))

            For j = 0 To CONSONANTI.Length - 1

                If (cognome(i) = CONSONANTI(j)) Then
                    treLettereCognome = treLettereCognome & cognome(i)
                End If

            Next
            i += 1
        Loop

        i = 0
        'se non ha ancora 3 consonanti sceglie fra le vocali
        Do While ((treLettereCognome.Length < 3) And (i < cognome.Length))

            For j = 0 To VOCALI.Length - 1
                If (cognome(i) = VOCALI(j)) Then
                    treLettereCognome = treLettereCognome & cognome(i)
                End If
            Next
            i += 1
        Loop

        'se non ha ancora 3 lettere aggiunge x per arrivare a 3
        If (treLettereCognome.Length < 3) Then
            Dim k As Integer
            For k = treLettereCognome.Length To k <= 2
                treLettereCognome = treLettereCognome & "X"
            Next
        End If

        Return treLettereCognome

    End Function

    Function calcolaNome(ByVal nome As String) As String
        'restituisce le 3 lettere relative al nome                                          

        Dim VOCALI As String = "AEIOU"
        Dim CONSONANTI As String = "BCDFGHJKLMNPQRSTVWXYZ"

        nome = stripAccentate(nome)
        Dim i As Integer = 0
        Dim cons As String = ""
        Dim treLettereNome As String = ""
        Dim j As Integer

        Do While ((cons.Length < 4) And (i < nome.Length))

            For j = 0 To CONSONANTI.Length - 1
                If (nome(i) = CONSONANTI(j)) Then
                    cons = cons & nome(i)
                End If
            Next
            i += 1

        Loop

        If (cons.Length > 3) Then

            'se ha 4 consonanti prende la 1a, 3a e 4a
            treLettereNome = cons(0).ToString() & cons(2).ToString() & cons(3).ToString()
        Else
            treLettereNome = cons
        End If

        i = 0
        'scorre il nome in cerca di vocali finchè $stringa non contiene 3 lettere

        Do While ((treLettereNome.Length < 3) And (i < nome.Length))

            For j = 0 To VOCALI.Length - 1
                If (nome(i) = VOCALI(j)) Then
                    treLettereNome = treLettereNome & nome(i)
                End If
            Next
            i += 1
        Loop

        'se non ha ancora 3 lettere aggiunge x per arrivare a 3
        If (treLettereNome.Length < 3) Then
            Dim k As Integer
            For k = treLettereNome.Length To k <= 2
                treLettereNome = treLettereNome & "X"
            Next
        End If

        Return treLettereNome
    End Function

    Function stripAccentate(ByVal s As String) As String

        Dim ACCENTATE As String = "ÀÈÉÌÒÙàèéìòù"
        Dim NOACCENTO As String = "AEEIOUAEEIOU"
        Dim tmpString As String = ""

        Dim i As Integer
        Dim j As Integer

        For i = 0 To s.Length - 1
            Dim accentata As Boolean = False
            Dim tmpIndex As Integer = 0
            For j = 0 To ACCENTATE.Length - 1
                If (s(i) = ACCENTATE(j)) Then
                    accentata = True
                    tmpIndex = j
                End If
            Next
            If (accentata) Then
                tmpString = tmpString & NOACCENTO(tmpIndex)
            Else
                tmpString = tmpString & s(i)
            End If
        Next

        Return tmpString

    End Function

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
	
		Session("DESTINAZIONEALTERNATIVA") = 0
		btnElimDest.enabled = false
		btnModDest.enabled = false
		Me.MaintainScrollPositionOnPostBack = True
        ' SESSION-TIMEOUT-REGISTRATION-1A: questa pagina non cambia la durata della sessione (prima la portava a 10 minuti
        ' per tutto il sito, anche per chi era collegato): vale la durata configurata.

        '--------------------[ I LISTINI AGEVOLATI NON DEVONO COMPARIRE SU WEBAFFARE ]-------------------------------
        'If (Session.Item("AziendaID") <> 2) Then
        '    Me.TableAgevolazioni.Visible = True
        '    Me.RequiredFieldValidator17.Enabled = True
        '    Me.RegularExpressionValidator4.Enabled = True
        'Else
        '    Me.TableAgevolazioni.Visible = False
        '    Me.RequiredFieldValidator17.Enabled = False
        '    Me.RegularExpressionValidator4.Enabled = False
        'End If
        'If Me.CheckBoxAgevolazione.Checked = False Then
        '    RequiredFieldValidator17.Enabled = False
        'End If
        '------------------------------------------------------------------------------------------------------------

		Me.TextBoxNote.visible = false
		
		If Not Me.Session("LoginId") Is Nothing Then
			pagetype = "Aggiornamento dati utente"
			Me.Panel_IndirizzoSecondarioContainer.Visible = False
			Me.PnlDestinazione.Visible = True
		else
			pagetype = "Registrazione al sito"
			Me.Panel_IndirizzoSecondarioContainer.Visible = True
			Me.PnlDestinazione.Visible = False
		end if
		Me.Title = Me.Title & " - " & pagetype
		
        If Not Page.IsPostBack Then
			BindLstDestinazione()
			Dim login As Boolean = true
			try
				If Me.Session("LoginId") Is Nothing Then
					login = false
				Else if Me.Session("LoginId") = String.Empty
					login = false
				End If
			catch
				If Me.Session("LoginId") = -1 Then
					login = false
				End If
			end try
            Me.lblSito.Text = Session("AziendaNome")
            If login Then
				
                'Me.imgModDatiAnagrafici.Visible = True
                Me.imgModIndirizzoP.Visible = True
                Me.imgModIndirizzoS.Visible = True
				Me.imgModFatturaElettronica.Visible = True
                btRegistrati.Visible = False

                'Nel caso l'utente sia già registrato devo nascondere il bottone di generazione del codice fiscale
                Me.Button_genera_codice_fiscale.Visible = False

                RequiredFieldValidator2.Enabled = False
                RequiredFieldValidator3.Enabled = False

                CaricaDati()
				
				Me.sceltatipologiacliente.Visible = false
				Me.tipologiacliente.Visible = true
				
				if Me.rTipoPrivato.enabled then
					Me.label1tipocliente.text = "Privato"
					Me.label2tipocliente.text = "Utente non titolare di partita iva oppure che effettua acquistti non per fini professionali."
				else if Me.rTipoAzienda.enabled then
					Me.label1tipocliente.text = "Azienda"
					Me.label2tipocliente.text = "Utente titolare di partita iva."
				else
					Me.label1tipocliente.text = "Pubblica Amministrazione"
					Me.label2tipocliente.text = "Per la pubblica amministrazione."
				End if
				Me.PnlPrivacy.Visible = False
            Else
			
				Me.PnlPrivacy.Visible = True
                Me.imgModAccesso.Visible = False
                'Me.imgModDatiAnagrafici.Visible = False
                Me.imgModIndirizzoP.Visible = False
                Me.imgModIndirizzoS.Visible = False
				Me.imgModFatturaElettronica.Visible = False
                btRegistrati.Visible = True
				
				Me.sceltatipologiacliente.Visible = true
				Me.tipologiacliente.Visible = false
				ShowAllowedCustomerTypes()
				
            End If
			
        End If

        'Dim TipoPrivato As CheckBox = Me.rTipoPrivato

        'If TipoPrivato.Checked Then
        '    Privato()
        'End If

        'Per codice fiscale
        covProvinciaNascita.Enabled = True
        covComuneNascita.Enabled = True

        'Nascondo il validatore del codice fiscale se si sta registrando un'azienda
        If Me.rTipoPrivato.Checked = True Then
            Me.RegularExpressionValidator6.ValidationExpression = regexCFPrivato
        Else 
            Me.RegularExpressionValidator6.ValidationExpression = regexCFAzienda 
        End If
		Me.tbCodiceFiscale.MaxLength = 16
		Me.tbCsdi.MaxLength = 7
		Me.lblPecAndSdi.Text = ""
    End Sub

    ' SITE-SALES-MODE-1A: nella pagina restano solo i tipi di cliente a cui il negozio vende. Se le impostazioni non si leggono si mostrano tutti:
    ' decide comunque il controllo all'invio.
    Private Sub ShowAllowedCustomerTypes()
        Dim settings As KeepStoreSalesSettings = Nothing
        Dim companyId As Integer = 0
        Integer.TryParse(Convert.ToString(Session("AziendaID")), companyId)
        Try
            settings = KeepStoreSalesMode.Load(companyId)
        Catch ex As Exception
            KeepStoreLog.Error("registrazione", "Impostazioni di vendita non leggibili: " & DescribeRegistrationError(ex), Nothing, HttpContext.Current)
        End Try
        If settings Is Nothing OrElse Not settings.IsChosen Then Return
        Me.rowTipoPrivato.Visible = settings.Allows(RegistrationCustomerType.PrivateCustomer)
        Me.rowTipoAzienda.Visible = settings.Allows(RegistrationCustomerType.Company)
        If Not Me.rowTipoPrivato.Visible Then
            Me.rTipoPrivato.Checked = False
            Me.rTipoAzienda.Checked = True
            Azienda()
        End If
    End Sub

    Private Function SelectedCustomerType() As RegistrationCustomerType
        Dim selected As RegistrationCustomerType = RegistrationCustomerType.None
        Dim count As Integer = 0
        If Me.rTipoPrivato.Checked Then selected = RegistrationCustomerType.PrivateCustomer : count += 1
        If Me.rTipoAzienda.Checked Then selected = RegistrationCustomerType.Company : count += 1
        If Me.rTipoPubblicaAmministrazione.Checked Then selected = RegistrationCustomerType.PublicBody : count += 1
        Return If(count = 1, selected, RegistrationCustomerType.None)
    End Function

    ' Condizioni del nuovo cliente (listino, IVA, permesso di ordinare), lette dal database all'invio: mai dalla sessione.
    Private newCustomerTerms As RegistrationTerms = Nothing

    Private Function PrepareRegistrationTerms() As Boolean
        newCustomerTerms = Nothing
        Me.lblEmail.Text = ""
        Dim companyId As Integer = 0
        Integer.TryParse(Convert.ToString(Session("AziendaID")), companyId)
        Dim settings As KeepStoreSalesSettings = KeepStoreSalesMode.Load(conn, companyId)
        If settings Is Nothing Then Throw New InvalidOperationException("azienda non trovata")
        Dim customerType As RegistrationCustomerType = SelectedCustomerType()
        Dim problem As String = settings.RegistrationProblem(customerType, Me.tbPartitaIva.Text, Me.tbCodiceFiscale.Text)
        If problem <> "" Then
            Me.lblEmail.Text = problem
            Me.lblEmail.Visible = True
            Return False
        End If
        newCustomerTerms = settings.TermsFor(customerType)
        Return True
    End Function

    Private Function IsCouponRegistration() As Boolean
        Dim stateValues() As String = Request.QueryString.GetValues("state")
        If stateValues IsNot Nothing AndAlso stateValues.Length = 1 AndAlso
           String.Equals(stateValues(0), "coupon", StringComparison.OrdinalIgnoreCase) Then
            Return True
        End If

        Try
            Dim referrer As Uri = Request.UrlReferrer
            Return referrer IsNot Nothing AndAlso referrer.IsAbsoluteUri AndAlso referrer.AbsoluteUri.Contains("coupon")
        Catch ex As UriFormatException
            Return False
        End Try
    End Function

    Protected Sub Page_PreInit(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreInit
        Page.MasterPageFile = If(IsCouponRegistration(), "Coupon.master", "Page.master")
    End Sub

    Protected Sub Page_PreLoad(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreLoad
        Dim TipoPrivato As CheckBox = Me.rTipoPrivato

        If TipoPrivato.Checked Then
            Privato()
        End If

        Dim nome As TextBox = Me.tbNomeCognome
        Session("nomecognome") = nome.Text

    End Sub

    Public Sub Registrazione()
        If (cbCondizioniVendita.Checked = True) And (cbPrivacy.Checked = True) Then
            If Not IsPasswordPolicyValid() Then
                Exit Sub
            End If
            ErrorCondizioni.Visible = False
            ErrorCondizioni.Text = vbCrLf & ErrorCondizioni.Text
            ControllaUser(Session("AziendaID"))
        Else
            ErrorCondizioni.Visible = True
            ErrorCondizioni.Focus()
        End If
    End Sub

    Private Function IsPasswordPolicyValid() As Boolean
        If tbPassword.Text Is Nothing OrElse tbPasswordConferma.Text Is Nothing Then
            Return False
        End If

        If tbPassword.Text.Length < MinPasswordLength OrElse tbPassword.Text.Length > MaxPasswordLength Then
            RegularExpressionValidator2.IsValid = False
            RegularExpressionValidator2.ErrorMessage = "La password deve avere tra 8 e 25 caratteri."
            Return False
        End If

        If Not String.Equals(tbPassword.Text, tbPasswordConferma.Text, StringComparison.Ordinal) Then
            CompareValidator1.IsValid = False
            Return False
        End If

        Return True
    End Function

    Public Sub ControllaUtente(ByVal aziendaId As Integer)
        Dim codice As String = 1

        cmd.CommandType = CommandType.Text
        cmd.Parameters.Clear()

        If Me.tbPartitaIva.Text.Trim <> "" Then
            cmd.CommandText = "Select Utenti.id from Utenti join utentitipo on Utenti.UtentiTipoId=utentitipo.id where Utenti.AziendeID=?aziendaId and Utenti.PIva=?Piva and utentitipo.Clienti = 1"
            cmd.Parameters.AddWithValue("?Piva", Me.tbPartitaIva.Text.Trim)
        Else
            cmd.CommandText = "Select Utenti.id from Utenti join utentitipo on Utenti.UtentiTipoId=utentitipo.id where Utenti.AziendeID=?aziendaId and CodiceFiscale=?CodiceFiscale and utentitipo.Clienti = 1"
            cmd.Parameters.AddWithValue("?CodiceFiscale", Me.tbCodiceFiscale.Text.Trim)
        End If
        cmd.Parameters.AddWithValue("?aziendaId", aziendaId)
        Dim dr As MySqlDataReader = cmd.ExecuteReader()
        dr.Read()

        If dr.HasRows Then
            'Se l'utente esiste già, blocco la registrazione
            'Me.tRegistrazione.Visible = False
            Me.principale.Visible = False
            Me.tError.Visible = True
            dr.Close()
            dr.Dispose()

        Else

            'Se non esiste lo registro
            dr.Close()
            dr.Dispose()

            cmd.Parameters.Clear()
            cmd.CommandText = "SELECT Max((Codice*1)+1) AS Cod FROM utenti"
            dr = cmd.ExecuteReader
            dr.Read()

            If dr.HasRows Then
                codice = dr.Item("Cod")
            End If

            dr.Close()
            dr.Dispose()

            'Controllo se ha richiesto l'attivazione di un listino agevolato
            If Me.CheckBoxAgevolazione.Checked = True Then
                Me.TextBoxNote.Text = "Agevolazione: " & Me.DropDownListAgevolazione.SelectedValue & "; Mail: " & Me.tbEmailIstituzionale.Text & "<br>" & Me.TextBoxNote.Text
            End If


            Dim added As Boolean = AggiungiUtente(codice)
            ' AUTH-EMAIL-UNIQUE-1A: account scritto (o fallito): il blocco si libera prima di newsletter ed e-mail, che possono essere lente.
            ReleaseRegistrationLock()
            If Not added Then
                Return
            End If
            ' SITE-ACCESS-HISTORY-1A: dopo il commit e prima di newsletter ed e-mail.
            KeepStoreAccessHistory.Record(HttpContext.Current, KeepStoreAccessHistory.EventRegistration, registeredCompanyId, registeredLoginId,
                StorefrontCommercialIsolationPolicy.PositiveInteger(Session("UTENTIID")))

            ' NEWSLETTER-WEB-1B / NEWSLETTER-DOUBLE-OPTIN-1A: casella vuota = nessuna chiamata (il cliente resta iscritto come oggi, consenso non verificato);
            ' spuntata = e-mail con il link di conferma; il consenso nasce solo alla conferma. Un errore qui non ferma la registrazione: l'account e gia creato.
            If Me.cbNewsletter.Checked Then
                RequestNewsletterConfirmation(registeredCompanyId, registeredEmail)
            End If

            ' SITE-SIGNUP-NOTICES-1A: prima l'avviso al negozio; solo se e partito la conferma non porta piu la copia nascosta.
            shopNoticeSent = KeepStoreSignupNotice.Send(HttpContext.Current, registeredCompanyId, BuildSignupInfo())

            Try
                'Invio l'email di registrazione effettuata
                Email("Conferma registrazione al sito ", 1)
            Catch ex As Exception
                KeepStoreLog.Error("registrazione", "Errore invio email registrazione account", ex, HttpContext.Current)
                'Se l'email esiste già lo blocco
                'Me.lblEmail.Text = "Email errata !!"
                'Me.tbEmail.Focus()
            End Try
            'Setto dove reindirizzare l'uitente
            If Session("StavonelCarrello") IsNot Nothing AndAlso Session("StavonelCarrello") = 1 Then
                Session("StavonelCarrello") = 0
                Session.Remove("RegistrationAwaitingApproval") ' dopo l'accesso lo dice il carrello
                Response.Redirect("carrello.aspx")
            ElseIf IsCouponRegistration() Then
                Session("Login_User") = tbUsername.Text
                Response.Redirect("registrazioneok.aspx?state=coupon")
            Else
                Response.Redirect("registrazioneok.aspx?redirect=" & Request.QueryString("redirect"))
            End If
        End If

        cmd.Dispose()
    End Sub


    Public Function AggiungiUtente(ByVal cod As Integer) As Boolean
            Dim companyId As Integer = 0
            Dim initialPriceListId As Integer = 0
            Integer.TryParse(Convert.ToString(Session("AziendaID")), companyId)
            If newCustomerTerms IsNot Nothing Then initialPriceListId = newCustomerTerms.PriceListId
            Dim assignment As StorefrontRegistrationAssignment = StorefrontCommercialIsolationPolicy.CreateRegistrationAssignment(
                companyId,
                initialPriceListId)
            If assignment Is Nothing Then
                Me.lblEmail.Text = "Si e' verificato un errore durante la registrazione. Contatta il supporto."
                Me.lblEmail.Visible = True
                Return False
            End If

            ' REGISTRATION-LOGIN-INSERT-1A: i limiti del modulo valgono solo nel browser; quelli delle routine del database si controllano qui, prima di scrivere.
            Dim lengthProblem As String = RegistrationLengthProblem()
            If lengthProblem <> "" Then
                Me.lblEmail.Text = lengthProblem
                Me.lblEmail.Visible = True
                Return False
            End If

            ' REGISTRATION-LOGIN-INSERT-1A: cliente, indirizzo, rapporto e accesso in UNA transazione (come il gestionale, frmUtente): se una scrittura fallisce
            ' non resta un cliente senza accesso (prima: conferma mostrata e cliente che non poteva entrare ne registrarsi di nuovo con lo stesso CF/P.IVA).
            ' Il commit avviene qui, prima della newsletter, che apre una sua transazione sulla stessa connessione.
            Dim previousUserId As Object = Session("UTENTIID")
            Dim stage As String = "cliente"
            Dim tr As MySqlTransaction = conn.BeginTransaction()
            Try
            cmd.Connection = conn
            cmd.Transaction = tr
            cmd.CommandType = CommandType.StoredProcedure
            cmd.CommandText = "Newutenti"
            cmd.Parameters.Clear()
            cmd.Parameters.AddWithValue("?parAziendeID", assignment.CompanyId)
            cmd.Parameters.AddWithValue("?parCodice", cod)
            cmd.Parameters.AddWithValue("?parUtentiTipoId", "2")
            cmd.Parameters.AddWithValue("?parRagioneSociale", Me.tbRagioneSociale.Text.ToString.ToUpper.Trim)
            cmd.Parameters.AddWithValue("?parCognomeNome", Me.tbNomeCognome.Text.ToString.ToUpper.Trim)
            cmd.Parameters.AddWithValue("?parPiva", Me.tbPartitaIva.Text.ToString.ToUpper.Trim)
            cmd.Parameters.AddWithValue("?parIndirizzo", Me.tbIndirizzo.Text.ToString.ToUpper.Trim)
            cmd.Parameters.AddWithValue("?parCitta", Me.ddlCitta.Text.ToString.ToUpper.Trim)
            cmd.Parameters.AddWithValue("?parProvincia", Me.tbProvincia.Text.ToString.ToUpper.Trim)
            cmd.Parameters.AddWithValue("?parCap", Me.tbCap.Text.ToString.ToUpper.Trim)
			Dim parPrivato As String
			If rTipoPubblicaAmministrazione.Checked = True Then
				parPrivato = "0"
			Else
				parPrivato = "1"
			End If
			Dim cf As String
			'if Me.tbCodiceFiscale.Text.ToString = "" then 
			'	cf = Me.tbPartitaIva.Text.ToString.ToUpper.Trim
			'else
				cf = Me.tbCodiceFiscale.Text.ToString.ToUpper.Trim
			'End if
			Dim parCodiceSdi As String
			If Me.tbCsdi.Text.ToString.ToUpper.Trim = "" Then
				parCodiceSdi = "0000000"
			else
				parCodiceSdi = Me.tbCsdi.Text.ToString.ToUpper.Trim
			End If
			cmd.Parameters.AddWithValue("?paremail_pec", Me.tbEmailPec.Text.ToString.ToUpper.Trim)
			cmd.Parameters.AddWithValue("?parcodice_sdi", parCodiceSdi)
            cmd.Parameters.AddWithValue("?parCodiceFiscale", cf)
            cmd.Parameters.AddWithValue("?parTelefono", Me.tbTelefono.Text.ToString.ToUpper.Trim)
			if Me.tbCellulare.Text<>"" then
				cmd.Parameters.AddWithValue("?parCellulare", Me.tbCellulare.Text.ToString.ToUpper.Trim)
			else 
				cmd.Parameters.AddWithValue("?parCellulare", dbNull.value)
			end if
            cmd.Parameters.AddWithValue("?parMsn", "")
            cmd.Parameters.AddWithValue("?parSkype", Me.tbSkype.Text.ToString.ToUpper.Trim)
			if Me.tbFax.Text<>"" then
				cmd.Parameters.AddWithValue("?parFax", Me.tbFax.Text.ToString.ToUpper.Trim)
			else 
				cmd.Parameters.AddWithValue("?parFax", dbNull.value)
			end if
            cmd.Parameters.AddWithValue("?parEmail", RegistrationEmail())
            cmd.Parameters.AddWithValue("?parListino", assignment.InitialPriceListId)
            cmd.Parameters.AddWithValue("?parUrl", Me.tbSito.Text.ToString.Trim)
            cmd.Parameters.AddWithValue("?parPrivacy", "1")
            cmd.Parameters.AddWithValue("?parAbilitato", "1")
            cmd.Parameters.AddWithValue("?parCanOrder", newCustomerTerms.CanOrder)
            cmd.Parameters.AddWithValue("?parIvaTipo", newCustomerTerms.VatMode)
            cmd.Parameters.AddWithValue("?parMagazziniID", Me.Session("MagazzinoDefault"))
            cmd.Parameters.AddWithValue("?paridEsenzioneIva", "-1")
            cmd.Parameters.AddWithValue("?parinfoNote", Me.TextBoxNote.Text.ToUpper.Trim)
            ' SITE-HTML-WISHLIST-EBAY-RETIRE-1A: i due parametri HTML qui sotto sono campi ritirati (PO 23/12/2026). Restano, a valore fisso,
            ' finche la firma della routine li dichiara: toglierli qui senza cambiare la routine ferma la registrazione.
            cmd.Parameters.AddWithValue("?pargenera_html_mail", "0")
            cmd.Parameters.AddWithValue("?parNewsLetter", "1")
            cmd.Parameters.AddWithValue("?pargenera_html_ebay", "0")
            cmd.Parameters.AddWithValue("?parContiId", "178")
            cmd.Parameters.AddWithValue("?parAbilitatoIvaReverseCharge", "-1")
            cmd.Parameters.AddWithValue("?parNazione", "IT")
			cmd.Parameters.AddWithValue("?parPrivato", parPrivato)
			cmd.Parameters.AddWithValue("?parEsigibilita", "I")
            ' GESTIONALE-UTENTI-DB-1B: lingua ed EORI del cliente, vuoti alla registrazione. Si passano SEMPRE: la routine di oggi
            ' li ignora (non li dichiara), quella nuova li dichiara e senza di essi rifiuterebbe la chiamata.
            cmd.Parameters.AddWithValue("?parLingua", DBNull.Value)
            cmd.Parameters.AddWithValue("?parEori", DBNull.Value)
            cmd.Parameters.AddWithValue("?parRetVal", "0")
			
            cmd.Parameters("?parRetVal").Direction = ParameterDirection.Output

            cmd.ExecuteNonQuery()

            cmd.Parameters.Clear()
            'UtentiID = cmd.Parameters("?parRetVal").Value

            stage = "lettura cliente"
            cmd.CommandType = CommandType.Text
            cmd.CommandText = "SELECT Id FROM utenti WHERE Codice=?codice AND AziendeID=?aziendaId ORDER BY Id DESC LIMIT 1"
			cmd.Parameters.AddWithValue("?codice", cod)
			cmd.Parameters.AddWithValue("?aziendaId", assignment.CompanyId)

            Dim createdUserFound As Boolean = False
            Using dr As MySqlDataReader = cmd.ExecuteReader()
                If dr.Read() Then
                    Session("UTENTIID") = dr.Item("Id")
                    createdUserFound = True
                End If
            End Using

            cmd.Parameters.Clear()

            If Not createdUserFound Then
                Throw New InvalidOperationException("cliente non trovato dopo Newutenti")
            End If

            'If (tbRagioneSocialeA.Text.ToString.Trim <> "") Or (tbNomeA.Text.ToString.Trim <> "") Then
            stage = "indirizzo"
            AggiungiUtenteIndirizzo(Session("UTENTIID"))
            'End If

            stage = "rapporto"
            AggiungiUtenteRapporto(Session("AZIENDAID"), Session("UTENTIID"))

            'Aggiungo l'utente alle credenziali di Accesso WEB
            stage = "accesso"
            AggiungiLogin(Session("UTENTIID"))
            registeredLoginId = KeepStoreAccessHistory.NewLoginId(conn, tr, Convert.ToInt32(Session("UTENTIID")))

            stage = "commit"
            tr.Commit()
            Catch ex As Exception
                Try
                    tr.Rollback()
                Catch
                End Try
                Session("UTENTIID") = previousUserId
                ' Mai il testo di MySQL nel registro: puo contenere i valori inseriti (per esempio un doppione); solo passo, tipo e numero.
                KeepStoreLog.Error("registrazione", "Registrazione annullata al passo " & stage & ": " & DescribeRegistrationError(ex), Nothing, HttpContext.Current)
                Me.lblEmail.Text = RegistrationFailedMessage
                Me.lblEmail.Visible = True
                Return False
            Finally
                cmd.Transaction = Nothing
                tr.Dispose()
            End Try

            ' NEWSLETTER-WEB-1B: azienda ed e-mail ESATTAMENTE quelle scritte da Newutenti, per il consenso alla newsletter.
            registeredCompanyId = assignment.CompanyId
            registeredEmail = RegistrationEmail()
            Session("RegistrationAwaitingApproval") = (newCustomerTerms.CanOrder = 0)

            Return True
    End Function

    Private Const RegistrationFailedMessage As String = "Si e' verificato un errore durante la registrazione: la registrazione non e stata completata. Riprova fra qualche minuto o contatta il supporto."

    Private Shared Function DescribeRegistrationError(ByVal ex As Exception) As String
        Dim mysqlError As MySqlException = TryCast(ex, MySqlException)
        If mysqlError IsNot Nothing Then
            Return "MySqlException " & mysqlError.Number.ToString()
        End If
        Return ex.GetType().Name
    End Function

    ' REGISTRATION-LOGIN-INSERT-1A. Lunghezze massime dei parametri delle routine (Newutenti, Newutentiindirizzi, Newlogin), sugli stessi valori che si salvano;
    ' il modulo ne permette di piu (telefono, cellulare e fax 25, nome e cognome e zona 100) e una richiesta costruita a mano non ha limiti.
    Private Function RegistrationLengthProblem() As String
        Dim separate As Boolean = UsesSeparateShippingAddress()
        Dim problem As String = LengthProblem("Nome utente", Me.tbUsername.Text.ToString.Trim.ToLower, 50)
        If problem = "" Then problem = LengthProblem("Email", RegistrationEmail(), 50)
        If problem = "" Then problem = LengthProblem("Telefono", If(separate, Me.tbTelefono2.Text, Me.tbTelefono.Text).ToString.ToUpper, 20)
        If problem = "" Then problem = LengthProblem("Cellulare", Me.tbCellulare.Text.ToString.ToUpper, 20)
        If problem = "" Then problem = LengthProblem("Fax", Me.tbFax.Text.ToString.ToUpper, 20)
        If problem = "" Then problem = LengthProblem("Nome", If(separate, Me.tbNomeA.Text, Me.tbNomeCognome.Text).ToString.ToUpper, 50)
        If problem = "" AndAlso separate Then problem = LengthProblem("Zona", Me.tbZona.Text.ToString.ToUpper, 50)
        If problem = "" Then problem = LengthProblem("Note", Me.TextBoxNote.Text.ToUpper.Trim, 250)
        Return problem
    End Function

    Private Shared Function LengthProblem(ByVal label As String, ByVal value As String, ByVal maxLength As Integer) As String
        If value IsNot Nothing AndAlso value.Length > maxLength Then
            Return label & ": al massimo " & maxLength.ToString() & " caratteri."
        End If
        Return ""
    End Function

    ' Destinazione diversa compilata per intero: l'indirizzo si scrive con i suoi campi (stessa condizione di AggiungiUtenteIndirizzo).
    Private Function UsesSeparateShippingAddress() As Boolean
        Return (tbRagioneSocialeA.Text <> "") AndAlso (tbIndirizzo2.Text <> "") AndAlso (getDdlCittaValue(ddlCitta2) <> "") AndAlso (tbProvincia2.Text <> "") AndAlso (tbCap2.Text <> "") AndAlso (tbTelefono2.Text <> "")
    End Function

    ' NEWSLETTER-DOUBLE-OPTIN-1A. Casella spuntata = richiesta di conferma via e-mail: il consenso (e la reiscrizione di un indirizzo disiscritto)
    ' nasce solo quando il destinatario conferma dal link (newsletter-conferma.aspx). Regole e transazioni in NewsletterConfirmationService e nel database.
    ' L'azienda della registrazione deve essere quella dell'host (marchio, URL del link e invio dalla stessa azienda). Nessun errore ferma la registrazione.
    Private Sub RequestNewsletterConfirmation(ByVal companyId As Integer, ByVal email As String)
        Try
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
            If tenant Is Nothing OrElse tenant.CompanyId <= 0 OrElse tenant.CompanyId <> companyId Then
                KeepStoreLog.Info("newsletter-conferma", "result=rejected code=tenant")
                Return
            End If
            Dim brand As New KeepStoreEmailBrandInfo()
            brand.CompanyName = tenant.CompanyName
            brand.SupportEmail = tenant.SupportEmail
            brand.Phone = tenant.SupportPhone
            brand.SiteUrl = tenant.CanonicalBaseUrl
            brand.LogoWeb = tenant.LogoFileName
            NewsletterConfirmationService.RequestConfirmation(conn, companyId, email, TextBoxText(Me.tbNomeCognome), tenant.CanonicalBaseUrl, brand, New TenantEmailDeliveryService())
        Catch ex As Exception
            KeepStoreLog.Info("newsletter-conferma", "result=failed code=" & ex.GetType().Name)
        End Try
    End Sub

    Protected Sub AggiungiUtenteRapporto(ByVal aziendaId As Integer, ByVal utenteId As String)
        cmd.Connection = conn
        cmd.CommandType = CommandType.Text
        cmd.Parameters.Clear()
        cmd.CommandText = "Select id from pagamentitipo where AziendeID=?aziendaId and Predefinito = 1"
        cmd.Parameters.AddWithValue("?aziendaId", aziendaId)

        ' REGISTRATION-LOGIN-INSERT-1A: lettore sempre chiuso, anche su errore (un lettore aperto impedirebbe l'annullamento della transazione)
        Dim pagamentoTipo As String = Nothing
        Using dr As MySqlDataReader = cmd.ExecuteReader()
            If dr.Read() Then
                pagamentoTipo = dr.Item("id").ToString
            End If
        End Using

        If pagamentoTipo IsNot Nothing Then
            cmd.CommandType = CommandType.StoredProcedure
            cmd.CommandText = "Newutentirapporto"
            cmd.Parameters.AddWithValue("?parUtenteId", utenteId)
            cmd.Parameters.AddWithValue("?parExtra", dbNull.value)
            ' SITE-HTML-WISHLIST-EBAY-RETIRE-1A: campo ritirato; il parametro resta finche la firma della routine lo dichiara.
            cmd.Parameters.AddWithValue("?parConOfferta", dbNull.value)
            cmd.Parameters.AddWithValue("?parSettore", dbNull.value)
            cmd.Parameters.AddWithValue("?parFido", dbNull.value)
            cmd.Parameters.AddWithValue("?parDataInizio", dbNull.value)
            cmd.Parameters.AddWithValue("?parDataFine", dbNull.value)
            cmd.Parameters.AddWithValue("?parTipoPagamento", pagamentoTipo)
            cmd.Parameters.AddWithValue("?parRetVal", "0")
            cmd.Parameters("?parRetVal").Direction = ParameterDirection.Output
            cmd.ExecuteNonQuery()
            cmd.Parameters.Clear()
            cmd.Dispose()
        Else
            cmd.Dispose()
        End If


    End Sub

    Protected Function getDdlCittaValue(ByVal ddlCitta As DropDownList) As String
		Dim value As String
		Try
			value = ddlCitta.Items(ddlCitta.SelectedIndex).Text
		Catch ex As Exception
			value = ""
        End Try
		return value
	End Function
	
    Public Sub AggiungiUtenteIndirizzo(ByVal UtenteId As Integer)
        Dim UtentiID As Integer = UtenteId
		'Response.Write("<script language='javascript'> alert('1'); </script>")
		
        ' REGISTRATION-LOGIN-INSERT-1A: un errore qui non si inghiotte piu: lo raccoglie AggiungiUtente, che annulla tutta la registrazione.
            cmd.CommandType = CommandType.StoredProcedure
            cmd.CommandText = "Newutentiindirizzi"	
            If UsesSeparateShippingAddress() Then
				cmd.Parameters.AddWithValue("?parUtenteId", UtenteId)
                cmd.Parameters.AddWithValue("?parRagioneSocialeA", Me.tbRagioneSocialeA.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parNomeA", Me.tbNomeA.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parIndirizzoA", Me.tbIndirizzo2.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parCittaA", Me.getDdlCittaValue(ddlCitta2).ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parCapA", Me.tbCap2.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parProvinciaA", Me.tbProvincia2.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parZona", Me.tbZona.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parNote", Me.tbNote.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parTelefonoA", Me.tbTelefono2.Text.ToString.ToUpper)
                if Me.tbCellulare.Text<>"" Then
					cmd.Parameters.AddWithValue("?parCellulareA", Me.tbCellulare.Text.ToString.ToUpper)
				else
					cmd.Parameters.AddWithValue("?parCellulareA", dbNull.value)
				end if
				if Me.tbFax.Text<>"" Then
					cmd.Parameters.AddWithValue("?parFaxA", Me.tbFax.Text.ToString.ToUpper)
				else
					cmd.Parameters.AddWithValue("?parFaxA", dbNull.value)
				end if
				cmd.Parameters.AddWithValue("?parNazioneA", "IT")
            Else
                cmd.Parameters.AddWithValue("?parUtenteId", UtenteId)
				cmd.Parameters.AddWithValue("?parRagioneSocialeA", Me.tbRagioneSociale.Text.ToString.ToUpper)
				cmd.Parameters.AddWithValue("?parNomeA", Me.tbNomeCognome.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parIndirizzoA", Me.tbIndirizzo.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parCittaA", Me.getDdlCittaValue(ddlCitta).ToUpper)
                cmd.Parameters.AddWithValue("?parCapA", Me.tbCap.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parProvinciaA", Me.tbProvincia.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parZona", "")
                cmd.Parameters.AddWithValue("?parNote", Me.TextBoxNote.Text.ToString.ToUpper)
                cmd.Parameters.AddWithValue("?parTelefonoA", Me.tbTelefono.Text.ToString.ToUpper)
				if Me.tbCellulare.Text<>"" Then
					cmd.Parameters.AddWithValue("?parCellulareA", Me.tbCellulare.Text.ToString.ToUpper)
				else
					cmd.Parameters.AddWithValue("?parCellulareA", dbNull.value)
				end if
				if Me.tbFax.Text<>"" Then
					cmd.Parameters.AddWithValue("?parFaxA", Me.tbFax.Text.ToString.ToUpper)
				else
					cmd.Parameters.AddWithValue("?parFaxA", dbNull.value)
				end if
				cmd.Parameters.AddWithValue("?parNazioneA", "IT")
                
            End If

            cmd.Parameters.AddWithValue("?parPredefinito", "1")
            ' GESTIONALE-UTENTI-DB-1B: la sede nasce attiva (non sospesa). Si passa SEMPRE, come lingua ed EORI del cliente.
            cmd.Parameters.AddWithValue("?parSospesa", 0)
            cmd.Parameters.AddWithValue("?parRetVal", "0")
            cmd.Parameters("?parRetVal").Direction = ParameterDirection.Output

            cmd.ExecuteNonQuery()

            cmd.Parameters.Clear()

            cmd.Dispose()
    End Sub

    Public Sub ControllaUser(ByVal aziendaId As Integer)
        cmd.Connection = conn
        cmd.CommandType = CommandType.Text
        cmd.Parameters.Clear()
        cmd.CommandText = "Select id from vlogin where AziendeID=?aziendaId And (Username =?Piva )"
        cmd.Parameters.AddWithValue("?aziendaId", aziendaId)
        cmd.Parameters.AddWithValue("?Piva", Me.tbUsername.Text)

        Dim dr As MySqlDataReader = cmd.ExecuteReader()
        dr.Read()

        If dr.HasRows Then
            'Se lo username esiste già lo blocco
            Me.lblUser.Text = "Username già esistente!"
            Me.tbUsername.Focus()
            dr.Close()
            dr.Dispose()
        Else
            'Altrimenti procedo
            Me.lblUser.Text = ""
            dr.Close()
            dr.Dispose()
            ControllaPIVA(Session("AziendaID"))
        End If

        cmd.Dispose()
    End Sub

    Public Sub ControllaPIVA(ByVal aziendaId As Integer)
        If tbPartitaIva.Text <> "" Then
            cmd.Connection = conn
            cmd.CommandType = CommandType.Text
            ' REGISTRATION-EMAIL-TRIM-1A: il comando e condiviso con ControllaUser, che ha gia aggiunto ?aziendaId e ?Piva (lo username): senza
            ' toglierli il connettore rifiutava il secondo ?Piva ("already been defined") e chi compilava la P.IVA non si registrava.
            cmd.Parameters.Clear()
            cmd.CommandText = "Select id from vlogin where AziendeID=?aziendaId and (Piva=?Piva )"
            cmd.Parameters.AddWithValue("?aziendaId", aziendaId)
            cmd.Parameters.AddWithValue("?Piva", Me.tbPartitaIva.Text)

            Dim dr As MySqlDataReader = cmd.ExecuteReader()
            dr.Read()

            If dr.HasRows Then
                'Se lo username esiste già lo blocco
                Me.lblPiva.Text = "P.IVA già presente!"
                Me.tbPartitaIva.Focus()
                dr.Close()
                dr.Dispose()
            Else
                'Altrimenti procedo
                Me.lblPiva.Text = ""
                dr.Close()
                dr.Dispose()
                ControllaEmail(Session("AziendaID"))
            End If

            cmd.Dispose()
        Else
            ControllaEmail(Session("AziendaID"))
        End If
    End Sub

    Public Sub ControllaEmail(ByVal aziendaId As Integer)
        ' REGISTRATION-EMAIL-TRIM-1A: si tolgono i parametri dei controlli precedenti (comando condiviso) e si cerca l'e-mail come si salva
        ' (RegistrationEmail), anche fra quelle salvate in passato con spazi ai lati (TRIM); le maiuscole non contano (collation della colonna).
        ' AUTH-EMAIL-UNIQUE-1A: controllo unico del sito (anche gli account con l'e-mail solo nell'anagrafica), sotto il blocco dell'azienda
        ' preso in btRegistrati_Click: due registrazioni insieme non passano entrambe.
        cmd.Parameters.Clear()
        If KeepStoreEmailUniqueness.IsTaken(conn, Nothing, aziendaId, RegistrationEmail(), 0) Then
            'Se l'email esiste già lo blocco
            Me.lblEmail.Text = "Email già esistente!"
            Me.tbEmail.Focus()
        Else
            'Altrimenti procedo
            Me.lblEmail.Text = ""
            ControllaUtente(Session("AziendaID"))
        End If

        cmd.Dispose()
    End Sub

    ' REGISTRATION-LOGIN-INSERT-1A: niente piu Catch vuoto (l'accesso non scritto lasciava un cliente che non poteva entrare): l'errore arriva ad AggiungiUtente.
    Public Sub AggiungiLogin(ByVal UtenteId As Integer)
            ' REGISTRATION-IP-LENGTH-1A: prima di costruire il comando condiviso (la lettura della capacita usa un comando suo).
            Dim clientIp As Object = RegistrationClientIp()
            cmd.CommandType = CommandType.StoredProcedure
            cmd.CommandText = "Newlogin"

            cmd.Parameters.AddWithValue("?parUtentiId", UtenteId)
            cmd.Parameters.AddWithValue("?parUsername", Me.tbUsername.Text.ToString.Trim.ToLower)
            cmd.Parameters.AddWithValue("?parPassword", Me.tbPassword.Text.ToString.Trim)
            cmd.Parameters.AddWithValue("?parEmail", RegistrationEmail())
            cmd.Parameters.AddWithValue("?parCognomeNome", Me.tbRagioneSociale.Text.ToString.Trim.ToUpper)
            cmd.Parameters.AddWithValue("?parUltimoAccesso", System.DateTime.Now)
            cmd.Parameters.AddWithValue("?parUltimoIp", clientIp)
            cmd.Parameters.AddWithValue("?parAbilitato", "1")
            cmd.Parameters.AddWithValue("?parPrivacy", "1")
            cmd.Parameters.AddWithValue("?parDataPassword", System.DateTime.Today)
            cmd.Parameters.AddWithValue("?parNumeroAccessi", "0")
            cmd.Parameters.AddWithValue("?parRetVal", "0")
            cmd.Parameters("?parRetVal").Direction = ParameterDirection.Output
            cmd.Parameters.AddWithValue("?parAbilitaListino", "0")

            cmd.ExecuteNonQuery()

            cmd.Parameters.Clear()

            cmd.Dispose()
    End Sub

    ' REGISTRATION-LOGIN-INSERT-1A / REGISTRATION-IP-LENGTH-1A: un IP piu lungo del parametro parUltimoIp di Newlogin farebbe fallire la registrazione.
    ' Il parametro e di 15 caratteri sui database non ancora allineati e di 45 dopo l'allineamento: la capacita la dichiara il database.
    ' Indirizzo normalizzato intero se ci sta, altrimenti NULL (mai troncato). Il primo accesso lo riscrive comunque (LoginAccessAuditRecorder).
    Private Function RegistrationClientIp() As Object
        Dim ip As String = LoginAccessAuditRecorder.NormalizeClientIp(Me.Request.UserHostAddress)
        If String.IsNullOrEmpty(ip) Then
            Return DBNull.Value
        End If
        Dim fitted As String = KeepStoreClientIpFit.Fit(ip, ReadNewloginIpCapacity())
        If fitted Is Nothing Then
            Return DBNull.Value
        End If
        Return fitted
    End Function

    ' Lunghezza del parametro parUltimoIp nello schema della connessione, con un comando proprio dentro la transazione della registrazione.
    ' Nessuna riga, NULL o errore di lettura = capacita sconosciuta (15, il valore storico).
    Private Function ReadNewloginIpCapacity() As Integer
        Dim declared As Object = Nothing
        Try
            Using q As New MySqlCommand("SELECT CHARACTER_MAXIMUM_LENGTH FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Newlogin' AND ROUTINE_TYPE = 'PROCEDURE' AND PARAMETER_NAME = 'parUltimoIp' LIMIT 1", conn, cmd.Transaction)
                declared = q.ExecuteScalar()
            End Using
        Catch ex As MySqlException
            declared = Nothing
        End Try
        Return KeepStoreClientIpFit.EffectiveCapacity(declared)
    End Function

    Public Sub Email(ByVal oggetto As String, ByVal tipo As Integer)
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then
            KeepStoreLog.Info("registrazione-email", "result=failed code=EMAIL_TENANT_UNAVAILABLE", HttpContext.Current)
            Return
        End If
        Dim aziendaId As Integer = tenant.CompanyId
        Dim rendered As KeepStoreEmailRenderResult = RenderAccountEmail(tipo)
        Dim request As New TenantEmailDeliveryRequest() With {
            .AziendaId = aziendaId,
            .CorrelationId = "account-" & Guid.NewGuid().ToString("N"),
            .Classification = If(tipo = 2, TenantEmailMessageClassifications.AccountProfileUpdated, TenantEmailMessageClassifications.AccountRegistration),
            .Subject = BuildAccountEmailSubject(tipo),
            .SkipAdministrativeCopy = (tipo = 1 AndAlso shopNoticeSent),
            .HtmlBody = rendered.HtmlBody,
            .PlainTextBody = rendered.PlainTextBody
        }
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = TextBoxText(Me.tbEmail), .DisplayName = TextBoxText(Me.tbNomeCognome)})

        Dim result As EmailDeliveryResult = New TenantEmailDeliveryService().Deliver(request)
        If result Is Nothing OrElse result.Status <> EmailTransportOperationStatus.Succeeded Then
            KeepStoreLog.Info("registrazione-email",
                              "result=failed code=" & If(result Is Nothing, "EMAIL_TRANSPORT_RESULT_NULL", result.Code) &
                              " classification=" & request.Classification &
                              " correlation=" & request.CorrelationId,
                              HttpContext.Current)
        End If
    End Sub

    Private Function BuildSignupInfo() As KeepStoreSignupInfo
        Dim info As New KeepStoreSignupInfo()
        info.CustomerType = SelectedCustomerType()
        info.CanOrder = newCustomerTerms.CanOrder
        info.Name = JoinNonEmpty(" ", TextBoxText(Me.tbRagioneSociale), TextBoxText(Me.tbNomeCognome))
        info.VatNumber = TextBoxText(Me.tbPartitaIva)
        info.City = JoinNonEmpty(" ", DropDownText(Me.ddlCitta), TextBoxText(Me.tbProvincia))
        info.Phone = If(TextBoxText(Me.tbTelefono) <> "", TextBoxText(Me.tbTelefono), TextBoxText(Me.tbCellulare))
        info.Email = registeredEmail
        Return info
    End Function

    Private Function RenderAccountEmail(ByVal tipo As Integer) As KeepStoreEmailRenderResult
        Dim brand As KeepStoreEmailBrandInfo = BuildAccountEmailBrand()
        Dim profile As KeepStoreAccountEmailProfile = BuildAccountEmailProfile()

        If tipo = 2 Then
            Return KeepStoreAccountEmailMessages.RenderProfileUpdated(brand, profile)
        End If

        Return KeepStoreAccountEmailMessages.RenderRegistration(brand, profile)
    End Function

    Private Function BuildAccountEmailSubject(ByVal tipo As Integer) As String
        If tipo = 2 Then
            Return KeepStoreEmailSubjects.AccountProfileUpdated(SessionText("AziendaNome"))
        End If

        Return KeepStoreEmailSubjects.Registration(SessionText("AziendaNome"))
    End Function

    Private Function BuildAccountEmailBrand() As KeepStoreEmailBrandInfo
        Dim brand As New KeepStoreEmailBrandInfo()
        brand.CompanyName = SessionText("AziendaNome")
        brand.SupportEmail = SessionText("AziendaEmail")
        brand.SiteUrl = BuildSiteHomeUrl()
        brand.LogoWeb = ExtractLogoFileName(SessionText("AziendaLogo"))
        Return brand
    End Function

    Private Function BuildAccountEmailProfile() As KeepStoreAccountEmailProfile
        Dim profile As New KeepStoreAccountEmailProfile()
        profile.DisplayName = TextBoxText(Me.tbNomeCognome)
        profile.Username = TextBoxText(Me.tbUsername)
        profile.Email = TextBoxText(Me.tbEmail).ToLowerInvariant()
        profile.BillingName = TextBoxText(Me.tbNomeCognome)
        profile.BillingCompany = TextBoxText(Me.tbRagioneSociale)
        profile.FiscalCode = TextBoxText(Me.tbCodiceFiscale)
        profile.VatNumber = TextBoxText(Me.tbPartitaIva)
        profile.BillingAddress = TextBoxText(Me.tbIndirizzo)
        profile.BillingCityLine = JoinNonEmpty(" ", TextBoxText(Me.tbCap), DropDownText(Me.ddlCitta), TextBoxText(Me.tbProvincia))
        profile.Phone = TextBoxText(Me.tbTelefono)
        profile.MobilePhone = TextBoxText(Me.tbCellulare)

        If HasShippingAddress() Then
            profile.ShippingName = TextBoxText(Me.tbNomeA)
            profile.ShippingCompany = TextBoxText(Me.tbRagioneSocialeA)
            profile.ShippingAddress = TextBoxText(Me.tbIndirizzo2)
            profile.ShippingCityLine = JoinNonEmpty(" ", TextBoxText(Me.tbCap2), SafeShippingCityText(), TextBoxText(Me.tbProvincia2))
            profile.ShippingPhone = TextBoxText(Me.tbTelefono2)
        Else
            profile.ShippingName = profile.BillingName
            profile.ShippingCompany = profile.BillingCompany
            profile.ShippingAddress = profile.BillingAddress
            profile.ShippingCityLine = profile.BillingCityLine
            profile.ShippingPhone = profile.Phone
        End If

        Return profile
    End Function

    Private Function HasShippingAddress() As Boolean
        Return TextBoxText(Me.tbRagioneSocialeA) <> "" AndAlso
               TextBoxText(Me.tbIndirizzo2) <> "" AndAlso
               SafeShippingCityText() <> "" AndAlso
               TextBoxText(Me.tbProvincia2) <> "" AndAlso
               TextBoxText(Me.tbCap2) <> ""
    End Function

    Private Function SafeShippingCityText() As String
        Try
            Return Convert.ToString(getDdlCittaValue(ddlCitta2)).Trim()
        Catch
            Return ""
        End Try
    End Function

    ' REGISTRATION-EMAIL-TRIM-1A: l'e-mail della registrazione come si salva (spazi ai lati tolti, minuscole con la cultura del sito, fissa it-IT
    ' nel web.config): la stessa per il controllo dei doppioni (ControllaEmail) e per le scritture (Newutenti, Newlogin, newsletter).
    Private Function RegistrationEmail() As String
        Return Me.tbEmail.Text.ToString.Trim.ToLower
    End Function

    Private Function TextBoxText(ByVal tb As TextBox) As String
        If tb Is Nothing OrElse tb.Text Is Nothing Then
            Return ""
        End If

        Return tb.Text.Trim()
    End Function

    Private Function DropDownText(ByVal ddl As DropDownList) As String
        If ddl Is Nothing Then
            Return ""
        End If

        Return Convert.ToString(ddl.Text).Trim()
    End Function

    Private Function SessionText(ByVal key As String) As String
        If Session Is Nothing OrElse Session(key) Is Nothing Then
            Return ""
        End If

        Return Convert.ToString(Session(key)).Trim()
    End Function

    Private Function BuildSiteHomeUrl() As String
        Dim host As String = SessionText("AziendaUrl")
        ' Nessun dominio fisso: se l'indirizzo della vetrina manca o non e' sicuro si usa l'URL canonico
        ' della vetrina risolta dall'host ("" se non si risolve).
        If String.IsNullOrWhiteSpace(host) OrElse
           host.StartsWith("//", StringComparison.Ordinal) OrElse
           host.StartsWith("data:", StringComparison.OrdinalIgnoreCase) OrElse
           host.StartsWith("javascript:", StringComparison.OrdinalIgnoreCase) Then
            Return StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, "/")
        End If

        If host.StartsWith("http://", StringComparison.OrdinalIgnoreCase) Then
            host = "https://" & host.Substring(7)
        ElseIf Not host.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then
            host = "https://" & host
        End If

        Return host.TrimEnd("/"c) & "/"
    End Function

    Private Function ExtractLogoFileName(ByVal logoPath As String) As String
        If String.IsNullOrWhiteSpace(logoPath) Then
            Return ""
        End If

        Dim normalized As String = logoPath.Replace("\"c, "/"c)
        Dim slashIndex As Integer = normalized.LastIndexOf("/"c)
        If slashIndex >= 0 AndAlso slashIndex < normalized.Length - 1 Then
            Return normalized.Substring(slashIndex + 1)
        End If

        Return normalized
    End Function

    Private Function JoinNonEmpty(ByVal separator As String, ParamArray values() As String) As String
        Dim parts As New List(Of String)()
        If values IsNot Nothing Then
            For Each value As String In values
                If Not String.IsNullOrWhiteSpace(value) Then
                    parts.Add(value.Trim())
                End If
            Next
        End If

        Return String.Join(separator, parts.ToArray())
    End Function

    Public Sub CaricaDati()
		' Declared before the Try so that the Finally closes this connection, not the class field.
		Dim conn As New MySqlConnection
        Try
			Dim cmd As New MySqlCommand
			conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            cmd.Connection = conn
            conn.Open()

            cmd.CommandType = CommandType.Text
            cmd.CommandText = "Select * from vlogin where id=?id"
            cmd.Parameters.AddWithValue("?id", Session("LoginID"))

            'cmd.CommandText = "Select * from vlogin LEFT OUTER JOIN UTENTIINDIRIZZI ON vlogin.UTENTIINDIRIZZIID = UTENTIINDIRIZZI.ID where UTENTIINDIRIZZI.PREDEFINITO = 1 AND vlogin.id=" & Session("LoginID")

            Dim dr As MySqlDataReader = cmd.ExecuteReader()
            dr.Read()

            If dr.HasRows Then

                Dim Username As TextBox = Me.tbUsername
                Dim Password As TextBox = Me.tbPassword
                Dim PasswordConferma As TextBox = Me.tbPasswordConferma
                Dim Email As TextBox = Me.tbEmail
                Dim EmailConferma As TextBox = Me.tbEmailConferma
                Dim NomeCognome As TextBox = Me.tbNomeCognome

                Username.Text = dr.Item("username").ToString

                Email.Text = dr.Item("email").ToString
                EmailConferma.Text = dr.Item("email").ToString

                NomeCognome.Text = dr.Item("utenticognomenome").ToString

                Dim RagioneSociale As TextBox = Me.tbRagioneSociale
                RagioneSociale.Text = dr.Item("RagioneSociale").ToString

                Dim Indirizzo As TextBox = Me.tbIndirizzo
                Indirizzo.Text = dr.Item("indirizzo").ToString

				Dim Cap As TextBox = Me.tbCap
                Cap.Text = dr.Item("cap").ToString
				
                'Dim Citta As TextBox = Me.tbCitta
                'Citta.Text = dr.Item("citta").ToString
				
				Dim Citta As DropDownList
				try
					riempi_ddl_citta(Cap.Text, ddlCitta, tbProvincia, dr.Item("citta").ToString)
				catch
					riempi_ddl_citta(Cap.Text, ddlCitta, tbProvincia)
				finally
					Citta = Me.ddlCitta
				end try 
				
                Dim Provincia As TextBox = Me.tbProvincia
                'Provincia.Text = dr.Item("provincia").ToString

                Dim CodiceFiscale As TextBox = Me.tbCodiceFiscale
                CodiceFiscale.Text = dr.Item("codicefiscale").ToString

                Dim PartitaIva As TextBox = Me.tbPartitaIva
                PartitaIva.Text = dr.Item("piva").ToString

                Dim Telefono As TextBox = Me.tbTelefono
                Telefono.Text = dr.Item("telefono").ToString 

                Dim Fax As TextBox = Me.tbFax
                Fax.Text = dr.Item("fax").ToString

                Dim Cellulare As TextBox = Me.tbCellulare
                Cellulare.Text = dr.Item("cellulare").ToString

				Dim emailPec As TextBox = Me.tbEmailPec
                emailPec.Text = dr.Item("email_pec").ToString
				
				Dim csdi As TextBox = Me.tbCsdi
                csdi.Text = dr.Item("codice_sdi").ToString
				
                Dim Skype As TextBox = Me.tbSkype
                Skype.Text = dr.Item("Skype").ToString

                If Not IsDBNull(dr.Item("infoNote")) Then
                    Dim Note As TextBox = Me.TextBoxNote
                    Note.Text = dr.Item("infoNote").ToString
                End If

                Dim Sito As TextBox = Me.tbSito
                Sito.Text = dr.Item("url").ToString

                Dim RagioneSocialeA As TextBox = Me.tbRagioneSocialeA
                Me.tbRagioneSocialeA.Text = dr("RagioneSocialeA").ToString

                'PANEL4

                Dim CondizioniVendita As CheckBox = Me.cbCondizioniVendita
                CondizioniVendita.Checked = True

                Dim Privacy As CheckBox = Me.cbPrivacy
                Privacy.Checked = True

                Username.Enabled = False
                Password.Enabled = False
                PasswordConferma.Enabled = False
                NomeCognome.Enabled = False
                RagioneSociale.Enabled = False
                Indirizzo.Enabled = False
                Citta.Enabled = False
                Provincia.Enabled = False
                Cap.Enabled = False
                CodiceFiscale.Enabled = False
                PartitaIva.Enabled = False
                'CondizioniVendita.Enabled = False
                'Privacy.Enabled = False
                'Privacy.Text = "ok"
                Sito.Enabled = False
                Telefono.Enabled = False
                Email.Enabled = False
                EmailConferma.Enabled = False
                Fax.Enabled = False
                Cellulare.Enabled = False
                Skype.Enabled = False
                tbRagioneSocialeA.Enabled = False
				emailPec.Enabled = False
				csdi.Enabled = False


                Dim Condizioni As TextBox = Me.tbCondizioni
                Condizioni.Text = "ok"

                Condizioni.Enabled = False

                If dr.Item("UtentiCognomeNome").ToString = "" Then
					If dr.Item("Privato").ToString = "1" Then
						rTipoAzienda.Checked = True
						rTipoPubblicaAmministrazione.Enabled = False
						Azienda()
					Else
						rTipoPubblicaAmministrazione.Checked = True
						rTipoAzienda.Enabled = False
						PubblicaAmministrazione()
					End If
                    

                    rTipoPrivato.Enabled = False
                Else
                    rTipoPrivato.Checked = True
                    Privato()
					rTipoPubblicaAmministrazione.Enabled = False
                    rTipoAzienda.Enabled = False
                End If

                Me.btRegistrati.Text = "AGGIORNA"

            End If

            dr.Close()
            dr.Dispose()


            cmd.CommandText = "SELECT * FROM utentiindirizzi where utenteid = ?id"
            cmd.Parameters.AddWithValue("?id", Session("UtentIId"))

            Dim dsdata As New DataSet

            Dim sqlAdp As New MySqlDataAdapter(cmd)
            sqlAdp.Fill(dsdata, "utentiindirizzi")


            If dsdata.Tables(0).Rows.Count > 1 Then

                For Each ROW As DataRow In dsdata.Tables(0).Select("PREDEFINITO = 1")

                    Dim RagioneSocialeA As TextBox = Me.tbRagioneSocialeA
                    RagioneSocialeA.Text = ROW("RagioneSocialeA").ToString

                    Dim NomeA As TextBox = Me.tbNomeA
                    NomeA.Text = ROW("NomeA").ToString

                    Dim Indirizzo2 As TextBox = Me.tbIndirizzo2
                    Indirizzo2.Text = ROW.Item("IndirizzoA").ToString

					Dim Cap2 As TextBox = Me.tbCap2
                    Cap2.Text = ROW.Item("CapA").ToString
					
                    riempi_ddl_citta(Cap2.Text, ddlCitta2, tbProvincia2, dr.Item("CittaA").ToString)
					Dim Citta2 As DropDownList = Me.ddlCitta2
					
					Dim Provincia2 As TextBox = Me.tbProvincia

                    'Dim Provincia2 As TextBox = Me.tbProvincia2
                    'Provincia2.Text = ROW.Item("ProvinciaA").ToString

                    Dim Zona As TextBox = Me.tbZona
                    Zona.Text = ROW.Item("Zona").ToString

                    Dim Note As TextBox = Me.tbNote
                    Note.Text = ROW.Item("Note").ToString

                    Dim Telefono2 As TextBox = Me.tbTelefono2
                    Telefono2.Text = ROW.Item("TelefonoA").ToString

                    Dim Fax2 As TextBox = Me.tbFax2
                    Fax2.Text = ROW.Item("FaxA").ToString

                    Dim Cellulare2 As TextBox = Me.tbCellulare2
                    Cellulare2.Text = ROW.Item("CellulareA").ToString

                    'Dim IndirizzoId As TextBox = Me.AccordionPane4.FindControl("tbIndirizzoId")
                    'IndirizzoId.Text = ROW.Item("UtentiIndirizziId").ToString

                    RagioneSocialeA.Enabled = False
                    NomeA.Enabled = False
                    Indirizzo2.Enabled = False
                    Citta2.Enabled = False
                    Provincia2.Enabled = False
                    Cap2.Enabled = False
                    Zona.Enabled = False
                    Note.Enabled = False
                    Telefono2.Enabled = False
                    Fax2.Enabled = False
                    Cellulare2.Enabled = False

                Next

            Else

                For Each ROW As DataRow In dsdata.Tables(0).Rows

                    Dim NomeA As TextBox = Me.tbNomeA
                    NomeA.Text = ROW("NomeA").ToString

                    Dim Indirizzo2 As TextBox = Me.tbIndirizzo2
                    Indirizzo2.Text = ROW.Item("IndirizzoA").ToString

					Dim Cap2 As TextBox = Me.tbCap2
                    Cap2.Text = ROW.Item("CapA").ToString

					riempi_ddl_citta(Cap2.Text, ddlCitta2, tbProvincia2, dr.Item("CittaA").ToString)
					Dim Citta2 As DropDownList = Me.ddlCitta2
					
					Dim Provincia2 As TextBox = Me.tbProvincia

                    'Dim Provincia2 As TextBox = Me.tbProvincia2
                    'Provincia2.Text = ROW.Item("ProvinciaA").ToString
                    
                    Dim Telefono2 As TextBox = Me.tbTelefono2
                    Telefono2.Text = ROW.Item("TelefonoA").ToString

                    Dim Fax2 As TextBox = Me.tbFax2
                    Fax2.Text = ROW.Item("FaxA").ToString

                    Dim Cellulare2 As TextBox = Me.tbCellulare2
                    Cellulare2.Text = ROW.Item("CellulareA").ToString

                    Dim Zona As TextBox = Me.tbZona
                    Zona.Text = ROW.Item("Zona").ToString

                    Dim Note As TextBox = Me.tbNote
                    Note.Text = ROW.Item("Note").ToString

                    'Dim IndirizzoId As TextBox = Me.AccordionPane4.FindControl("tbIndirizzoId")
                    'IndirizzoId.Text = ROW.Item("UtentiIndirizziId").ToString

                    NomeA.Enabled = False
                    Indirizzo2.Enabled = False
                    Citta2.Enabled = False
                    Provincia2.Enabled = False
                    Cap2.Enabled = False
                    Zona.Enabled = False
                    Note.Enabled = False
                    Telefono2.Enabled = False
                    Fax2.Enabled = False
                    Cellulare2.Enabled = False

                Next

            End If

            'Dim drSecondario As MySqlDataReader = cmd.ExecuteReader()
            'drSecondario.Read()


            cmd.Dispose()

            cbCondizioniVendita.Enabled = False
            cbPrivacy.Enabled = False

        Catch ex As Exception
			
        Finally

            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If

        End Try

    End Sub

    Public Sub AggiornaDati()

        Try

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text
            cmd.CommandText = "update login set email=?email where ID=?id"
            cmd.Parameters.AddWithValue("?email", Me.tbEmail.Text)
            cmd.Parameters.AddWithValue("?id", Session("LoginID"))
            cmd.ExecuteNonQuery()

            Dim sqlUtenti As String = ""

            sqlUtenti = " update utenti set "
            sqlUtenti &= " telefono=?telefono, "
            sqlUtenti &= " fax=?fax, "
            sqlUtenti &= " cellulare=?cellulare, "
            sqlUtenti &= " Skype=?Skype, "
            sqlUtenti &= " infoNote=?infoNote, "
            sqlUtenti &= " url=?url, "
            sqlUtenti &= " Email=?Email "
            sqlUtenti &= " where ID=?id"

            cmd.CommandText = sqlUtenti
            cmd.Parameters.AddWithValue("?telefono", Me.tbTelefono.Text.ToUpper)
            cmd.Parameters.AddWithValue("?fax", Me.tbFax.Text.ToUpper)
            cmd.Parameters.AddWithValue("?cellulare", Me.tbCellulare.Text.ToUpper)
            cmd.Parameters.AddWithValue("?Skype", Me.tbSkype.Text.ToUpper)
            cmd.Parameters.AddWithValue("?infoNote", Me.TextBoxNote.Text.ToUpper)
            cmd.Parameters.AddWithValue("?url", Me.tbSito.Text.ToUpper)
            cmd.Parameters.AddWithValue("?Email", Me.tbEmail.Text.ToUpper)
            cmd.Parameters.AddWithValue("?id", Session("UtentiID"))
            cmd.ExecuteNonQuery()


            Dim sqlIndirizzi As String = ""

            sqlIndirizzi = "update utentiindirizzi set Ragionesocialea=?Ragionesocialea" &
            ", NomeA=?NomeA, indirizzoa=?indirizzoa, cittaa=?cittaa, provinciaa=?provinciaa, capa=?capa, zona=?zona, note=?note, predefinito=1 where ID=?id"

            cmd.CommandText = sqlIndirizzi
            cmd.Parameters.AddWithValue("?Ragionesocialea", Me.tbRagioneSocialeA.Text.ToUpper.Replace("'", "''"))
            cmd.Parameters.AddWithValue("?NomeA", Me.tbNomeA.Text.ToUpper.Replace("'", "''"))
            cmd.Parameters.AddWithValue("?indirizzoa", Me.tbIndirizzo2.Text.ToUpper.Replace("'", "''"))
            cmd.Parameters.AddWithValue("?cittaa", Me.getDdlCittaValue(ddlCitta2).ToUpper.Replace("'", "''"))
            cmd.Parameters.AddWithValue("?provinciaa", Me.tbProvincia2.Text.ToUpper.Replace("'", "''"))
            cmd.Parameters.AddWithValue("?capa", Me.tbCap2.Text.ToUpper)
            cmd.Parameters.AddWithValue("?zona", Me.tbZona.Text.ToUpper.Replace("'", "''"))
            cmd.Parameters.AddWithValue("?note", Me.tbNote.Text.ToUpper.Replace("'", "''"))
            cmd.Parameters.AddWithValue("?id", Me.tbIndirizzoId.Text.ToUpper)
            cmd.ExecuteNonQuery()
            cmd.Dispose()

            'Me.tRegistrazione.Visible = False
            Me.tConclusa.Visible = False
            Me.tAggiorna.Visible = True

            Try
                Email("Profilo aggiornato sul sito ", 2)
            Catch ex As Exception
                KeepStoreLog.Error("registrazione", "Errore invio email aggiornamento profilo", ex, HttpContext.Current)
            End Try

        Catch ex As Exception

        End Try

    End Sub

    Protected Sub rTipoPrivato_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles rTipoPrivato.CheckedChanged
        Privato()
    End Sub

    Public Sub Privato()
        Me.lblRagioneSociale.Text = "Cognome / <br>Ragione Sociale *"
        '--------------------------------------------------------------
        Me.lblNomeCognome.Text = "Nome *"
		Me.lblNomeCognome.Visible = True
        Me.tbNomeCognome.Visible = True
        Me.RequiredFieldValidator7.Visible = True
		Me.Panel_Fattura_Elettronica.Visible = True
        '---------------------------------------------------------------
        'Me.tbPartitaIva.Text = ""
        'Me.tbPartitaIva.Enabled = False
        Me.RequiredFieldValidator16.Visible = False
        'Me.tbPartitaIva.Visible = False
        'Me.lblPartitaIva.Visible = False
        'Label1.Visible = False
        '---------------------------------------------------------------
        If tbCodiceFiscale.Text <> "" Then
            'Me.Button_genera_codice_fiscale.Visible = False
            Me.TableAgevolazioni.Visible = False
        Else
            Me.Button_genera_codice_fiscale.Visible = True
            Me.TableAgevolazioni.Visible = True
        End If

        Me.label_codice_fiscale.Text = "Codice Fiscale *"
        RequiredFieldValidator12.Enabled = True
        Me.RegularExpressionValidator6.ValidationExpression = regexCFPrivato
		Me.tbCodiceFiscale.MaxLength = 16
    End Sub

    Public Sub Azienda()
        'tbRagioneSociale.Text = ""
        tbNomeCognome.Text = ""

        Me.lblRagioneSociale.Text = "Ragione Sociale *"
        '--------------------------------------------------------------
        'Me.lblNomeCognome.Text = "Nome e Cognome *"
        'Me.tbNomeCognome.Visible = False
        'Me.tbNomeCognome.Text = " "
        Me.tbNomeCognome.Visible = False
        Me.lblNomeCognome.Visible = False
        Me.RequiredFieldValidator7.Visible = False
        '---------------------------------------------------------------
        'Me.tbPartitaIva.Enabled = True
        Me.tbPartitaIva.Visible = True
        Me.lblPartitaIva.Visible = True
		Me.RequiredFieldValidator16.Visible = True
        Label1.Visible = True
		Me.Panel_Fattura_Elettronica.Visible = True
        '---------------------------------------------------------------
        Me.Panel_Cod_fiscale.Visible = False
        Me.Button_genera_codice_fiscale.Visible = False
		Me.lblPartitaIva.Text = "Partita Iva *"
        Me.label_codice_fiscale.Text = "Codice Fiscale"
        RequiredFieldValidator12.Enabled = False
        Me.RegularExpressionValidator6.ValidationExpression = regexCFAzienda
		Me.tbCodiceFiscale.MaxLength = 16
		Me.tbCsdi.MaxLength = 7
    End Sub
	
	Public Sub PubblicaAmministrazione()
        'tbRagioneSociale.Text = ""
        tbNomeCognome.Text = ""

        Me.lblRagioneSociale.Text = "Ragione Sociale *"
        '--------------------------------------------------------------
        'Me.lblNomeCognome.Text = "Nome e Cognome *"
        'Me.tbNomeCognome.Visible = False
        'Me.tbNomeCognome.Text = " "
        Me.tbNomeCognome.Visible = False
        Me.lblNomeCognome.Visible = False
        Me.RequiredFieldValidator7.Visible = False
        '---------------------------------------------------------------
        'Me.tbPartitaIva.Enabled = True
        Me.tbPartitaIva.Visible = True
        Me.lblPartitaIva.Visible = True
		Me.RequiredFieldValidator16.Visible = False
        Label1.Visible = True
		Me.Panel_Fattura_Elettronica.Visible = True
        '---------------------------------------------------------------
        Me.Panel_Cod_fiscale.Visible = False
        Me.Button_genera_codice_fiscale.Visible = False
		Me.lblPartitaIva.Text = "Partita Iva"
        Me.label_codice_fiscale.Text = "Codice Fiscale *"
        RequiredFieldValidator12.Enabled = True
        Me.RegularExpressionValidator6.ValidationExpression = regexCFAzienda
		Me.tbCodiceFiscale.MaxLength = 16
		Me.tbCsdi.MaxLength = 7
    End Sub

    Protected Sub rTipoAzienda_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles rTipoAzienda.CheckedChanged
        Azienda()
    End Sub
	
	Protected Sub rTipoPubblicaAmministrazione_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles rTipoPubblicaAmministrazione.CheckedChanged
        PubblicaAmministrazione()
    End Sub

    Protected Sub btRegistrati_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btRegistrati.Click
        
		Page.Validate()
		Dim datiFatturaElettronicaValidi As Boolean = true
		if Me.rTipoAzienda.checked then
			if Me.tbEmailPec.Text.trim = "" Then
				if Me.tbCsdi.Text.trim.Length < 7 OrElse Me.tbCsdi.Text.trim = "0000000" Then
					datiFatturaElettronicaValidi = false
					Me.lblPecAndSdi.Text = "La PEC o il codice SDI devono contenere un valore valido"
				End If
			else
				if (Me.tbCsdi.Text.trim.Length > 0 AndAlso Me.tbCsdi.Text.trim.Length < 7) OrElse Me.tbCsdi.Text.trim = "0000000" Then
					datiFatturaElettronicaValidi = false
					Me.lblPecAndSdi.Text = "La PEC o il codice SDI devono contenere un valore valido"
				End if 
			End If
		else if Me.rTipoPubblicaAmministrazione.checked
			if Me.tbCsdi.Text.trim.Length < 7 Then
				datiFatturaElettronicaValidi = false
				Me.lblPecAndSdi.Text = "Il codice SDI deve contenere un valore valido"
			End If
		End if
		
REM for each validator As BaseValidator in Page.Validators
    REM if validator.Enabled And Not validator.IsValid Then
		REM Response.Write("<script language='javascript'> alert('" & validator.ClientID & "'); </script>")
	REM end if
REM next

		if Page.IsValid AndAlso datiFatturaElettronicaValidi Then
		
			Try
				' AUTH-EMAIL-UNIQUE-1A: connessione senza pool, perche tiene il blocco dell'azienda: chiusa, MySQL lo libera comunque.
				conn.ConnectionString = KeepStoreEmailUniqueness.WithoutPooling(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
				conn.Open()

				If Not Me.Session("LoginId") Is Nothing Then
					' AUTH-CREDENTIALS-OLD-PASSWORD-1A: chi e gia collegato non ha questo pulsante; una richiesta costruita a mano
					' non aggiorna nulla (prima riscriveva anche l'e-mail di accesso senza chiedere la password).
					
				ElseIf PrepareRegistrationTerms() Then
				
					'Caso di Registrazione
					Integer.TryParse(Convert.ToString(Session("AziendaID")), registrationLockCompanyId)
					If KeepStoreEmailUniqueness.AcquireCompanyLock(conn, registrationLockCompanyId) Then
						registrationLockHeld = True
						Registrazione()
					Else
						Me.lblEmail.Text = KeepStoreEmailUniqueness.BusyMessage
						Me.lblEmail.Visible = True
					End If
				End If

			Catch ex As System.Threading.ThreadAbortException
				' REGISTRATION-LOGIN-INSERT-1A: e il Response.Redirect di una registrazione riuscita, non un errore (ASP.NET la rilancia da solo).
			Catch ex As Exception
				' REGISTRATION-LOGIN-INSERT-1A: prima nessun messaggio e nessuna traccia; ora registro (passo, tipo, numero MySQL, mai il testo) e avviso.
				KeepStoreLog.Error("registrazione", "Registrazione interrotta: " & DescribeRegistrationError(ex), Nothing, HttpContext.Current)
				Me.lblEmail.Text = RegistrationFailedMessage
				Me.lblEmail.Visible = True

			Finally

				ReleaseRegistrationLock()
				If conn.State = ConnectionState.Open Then
					conn.Close()
					conn.Dispose()
				End If

			End Try
		End If	

    End Sub

    ' AUTH-CREDENTIALS-OLD-PASSWORD-1A: per chi e gia collegato il riquadro "DATI ACCESSO" e di sola lettura. La password di accesso non
    ' viene MAI mandata al browser (ne nel campo ne nello stato della pagina) e questa pagina non scrive piu nome utente, password o e-mail:
    ' la password si cambia in password.aspx, che chiede quella attuale; l'e-mail in "Dati account".
    Private Function IsSignedInForAccessPanel() As Boolean
        Dim loginIdValue As Integer = 0
        Try
            Integer.TryParse(Convert.ToString(Me.Session("LoginId")), loginIdValue)
        Catch
            loginIdValue = 0
        End Try
        Return loginIdValue > 0
    End Function

    Private Sub ApplySignedInAccessPanel()
        Dim signedIn As Boolean = IsSignedInForAccessPanel()
        Me.tbPassword.Attributes.Remove("value")
        Me.tbPasswordConferma.Attributes.Remove("value")
        Me.imgModAccesso.Visible = False
        Me.rowAccessoPassword.Visible = Not signedIn
        Me.rowAccessoPasswordConferma.Visible = Not signedIn
        Me.rowAccessoEmailConferma.Visible = Not signedIn
        Me.rowAccessoLinks.Visible = signedIn
        If signedIn Then
            Me.tbUsername.Enabled = False
            Me.tbEmail.Enabled = False
            Me.tbPassword.Text = String.Empty
            Me.tbPasswordConferma.Text = String.Empty
        End If
    End Sub

    Protected Sub Page_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreRender
        ApplySignedInAccessPanel()
    End Sub

    Protected Sub imgModAccesso_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles imgModAccesso.Click
        ' Il riquadro dei dati di accesso e di sola lettura: una richiesta arrivata comunque a questo pulsante non apre e non salva nulla.
        ApplySignedInAccessPanel()
    End Sub

	Protected Sub enable_Accesso(ByVal enable As boolean)
        Me.tbPassword.Enabled = enable
        Me.tbPasswordConferma.Enabled = enable
        Me.tbEmail.Enabled = enable
        Me.tbEmailConferma.Enabled = enable
	
		Dim img As Button = Me.imgModAccesso
	
		If enable Then
			img.ValidationGroup = "registrazione_Accesso"
			img.Text = "SALVA"
			img.BackColor=System.Drawing.Color.FromName("green")
		else
			img.ValidationGroup = Nothing
			img.Text = "MODIFICA"
			img.BackColor=System.Drawing.Color.FromName("red")
		End If
	End Sub
	
    Protected Sub imgModDatiAnagrafici_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles imgModDatiAnagrafici.Click
        Try
			Me.rTipoAzienda.Enabled = False
            Me.rTipoPrivato.Enabled = False

            If imgModDatiAnagrafici.Text = "MODIFICA" Then
			
				enable_DatiAnagrafici(True)
				
            ElseIf imgModDatiAnagrafici.Text = "SALVA" Then
			
                enable_DatiAnagrafici(False)
				
                Dim sqlDatiAnagrafici As String = ""
                sqlDatiAnagrafici = " UPDATE UTENTI SET "
                sqlDatiAnagrafici &= " cognomenome = ?cognomenome, "
                sqlDatiAnagrafici &= " ragionesociale = ?RAGIONESOCIALE, "
                sqlDatiAnagrafici &= " codicefiscale = ?codicefiscale, "
                sqlDatiAnagrafici &= " piva = ?piva "
                sqlDatiAnagrafici &= " WHERE ID=?UTENTIID"

                conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
                cmd.Connection = conn

                conn.Open()

                cmd.CommandType = CommandType.Text
                cmd.CommandText = sqlDatiAnagrafici
                cmd.Parameters.AddWithValue("?RAGIONESOCIALE", tbRagioneSociale.Text.Replace("'", "''"))
                cmd.Parameters.AddWithValue("?piva", tbPartitaIva.Text.Replace("'", "''"))
                cmd.Parameters.AddWithValue("?codicefiscale", tbCodiceFiscale.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?cognomenome", tbNomeCognome.Text.Replace("'", "''"))
                cmd.Parameters.AddWithValue("?UTENTIID", Me.Session("UTENTIID"))
                cmd.ExecuteNonQuery()

                sqlDatiAnagrafici = "UPDATE LOGIN SET COGNOMENOME = ?RAGIONESOCIALE"
                sqlDatiAnagrafici &= " WHERE ID=?id"
                cmd.CommandText = sqlDatiAnagrafici
                cmd.Parameters.AddWithValue("?RAGIONESOCIALE", tbRagioneSociale.Text.Replace("'", "''"))
                cmd.Parameters.AddWithValue("?id", Me.Session("LOGINID"))
                cmd.ExecuteNonQuery()

                CaricaDati()

            End If

        Catch ex As Exception

        Finally
            conn.Close()
        End Try
    End Sub

	Protected Sub enable_DatiAnagrafici(ByVal enable As boolean)
		Me.tbRagioneSociale.Enabled = enable
        Me.tbCodiceFiscale.Enabled = enable
        Me.tbPartitaIva.Enabled = enable
        Me.tbNomeCognome.Enabled = enable
	
		Dim img As Button = Me.imgModDatiAnagrafici
	
		If enable Then
			img.ValidationGroup = "registrazione_DatiAnagrafici"
			img.Text = "SALVA"
			img.BackColor=System.Drawing.Color.FromName("green")
		else
			img.ValidationGroup = Nothing
			img.Text = "MODIFICA"
			img.BackColor=System.Drawing.Color.FromName("red")
		End If
	End Sub
	
    Protected Sub imgModIndirizzoP_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles imgModIndirizzoP.Click
        Try

            If Me.imgModIndirizzoP.Text = "MODIFICA" Then

				enable_mod_panel(Panel.Fatturazione)
				
            ElseIf Me.imgModIndirizzoP.Text = "SALVA" Then

                enable_indirizzoP(False)
				
                Dim sqlIndirizzoP As String = ""
                sqlIndirizzoP = " UPDATE UTENTI SET "
                sqlIndirizzoP &= " indirizzo = ?indirizzo, "
                sqlIndirizzoP &= " citta = ?citta, "
                sqlIndirizzoP &= " provincia = ?provincia, "
                sqlIndirizzoP &= " cap = ?cap, "
                sqlIndirizzoP &= " telefono = ?telefono, "
                sqlIndirizzoP &= " fax = ?fax, "
                sqlIndirizzoP &= " cellulare = ?cellulare, "
                sqlIndirizzoP &= " Skype = ?Skype, "
                sqlIndirizzoP &= " url = ?url "
                sqlIndirizzoP &= " WHERE ID=?UTENTIID"

                conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
                cmd.Connection = conn

                conn.Open()

                cmd.CommandType = CommandType.Text
                cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
                cmd.Parameters.AddWithValue("?indirizzo", tbIndirizzo.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?citta", getDdlCittaValue(ddlCitta).Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?provincia", tbProvincia.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?cap", tbCap.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?telefono", tbTelefono.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?fax", tbFax.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?cellulare", tbCellulare.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?Skype", tbSkype.Text.Replace("'", "''").ToUpper)
                cmd.Parameters.AddWithValue("?url", tbSito.Text.Replace("'", "''").ToUpper)

                cmd.CommandText = sqlIndirizzoP

                cmd.ExecuteNonQuery()

                CaricaDati()

            End If

        Catch ex As Exception

        Finally
            conn.Close()
        End Try

    End Sub
	
	Protected Sub enable_indirizzoP(ByVal enable As boolean)
		Me.tbIndirizzo.Enabled = enable
        Me.ddlCitta.Enabled = enable
        Me.tbProvincia.Enabled = enable
        Me.tbCap.Enabled = enable
		Me.tbTelefono.Enabled = enable
        Me.tbFax.Enabled = enable
        Me.tbCellulare.Enabled = enable
        Me.tbSkype.Enabled = enable
        Me.tbSito.Enabled = enable
	
		Dim img As Button = Me.imgModIndirizzoP
	
		If enable Then
			img.ValidationGroup = "registrazione_indirizzoP"
			img.Text = "SALVA"
			img.BackColor=System.Drawing.Color.FromName("green")
		else
			img.ValidationGroup = Nothing
			img.Text = "MODIFICA"
			img.BackColor=System.Drawing.Color.FromName("red")
		End If
	End Sub

	Protected Sub enable_FatturaElettronica(ByVal enable As boolean)
		Me.tbEmailPec.Enabled = enable
		Me.tbCsdi.Enabled = enable
	
		Dim img As Button = Me.imgModFatturaElettronica
	
		If enable Then
			img.ValidationGroup = "registrazione_FatturaElettronica"
			img.Text = "SALVA"
			img.BackColor=System.Drawing.Color.FromName("green")
		else
			img.ValidationGroup = Nothing
			img.Text = "MODIFICA"
			img.BackColor=System.Drawing.Color.FromName("red")
		End If
	End Sub
	
	Protected Sub imgModDestinazione_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles imgModDestinazione.Click
		enable_mod_panel(Panel.Spedizione, "mod")
    End Sub
	
	Protected Sub imgInsDestinazione_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles imgInsDestinazione.Click
		enable_mod_panel(Panel.Spedizione, "ins")
    End Sub
	
	Protected Sub imgModFatturaElettronica_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles imgModFatturaElettronica.Click
        Try

            If Me.imgModFatturaElettronica.Text = "MODIFICA" Then
				enable_mod_panel(Panel.FatturaElettronica)
            ElseIf Me.imgModFatturaElettronica.Text = "SALVA" Then
                enable_FatturaElettronica(False)
				
                Dim sqlFatturaElettronica As String = ""
                sqlFatturaElettronica = " UPDATE UTENTI SET "
                sqlFatturaElettronica &= " email_pec = ?emailPec, "
                sqlFatturaElettronica &= " codice_sdi = ?sdi "
                sqlFatturaElettronica &= " WHERE ID=?UTENTIID"

                conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
                cmd.Connection = conn

                conn.Open()

                cmd.CommandType = CommandType.Text
                cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
                cmd.Parameters.AddWithValue("?emailPec", tbEmailPec.Text.ToUpper)
                cmd.Parameters.AddWithValue("?sdi", tbCsdi.Text.ToUpper)
                cmd.CommandText = sqlFatturaElettronica

                cmd.ExecuteNonQuery()

                CaricaDati()

            End If

        Catch ex As Exception

        Finally
            conn.Close()
        End Try

    End Sub

	
	
    Protected Sub imgModIndirizzoS_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles imgModIndirizzoS.Click
        Try

            If Me.imgModIndirizzoS.Text = "MODIFICA" Then

                enable_indirizzoS(True)
				
            ElseIf Me.imgModIndirizzoS.Text = "SALVA" Then

                enable_indirizzoS(False)
				
                conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
                cmd.Connection = conn

                conn.Open()

                Dim sqlIndirizzoS As String = ""

                ' controllo se l'utente ha già inserito una seconda destinazione
                Dim sqlString As String = ""

                sqlString = " SELECT COUNT(ID) AS TOT "
                sqlString &= " FROM utentiindirizzi "
                sqlString &= " WHERE UTENTEID = ?UTENTIID "

                cmd.CommandType = CommandType.Text
                cmd.CommandText = sqlString
                cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
                Dim tot As Integer = cmd.ExecuteScalar

                If tot >= 1 Then
                    'Aggiorno l'indirizzo secondario predefinito

                    sqlIndirizzoS = " UPDATE utentiindirizzi SET "
                    sqlIndirizzoS &= " RagioneSocialeA = ?RAGIONESOCIALEA, "
                    sqlIndirizzoS &= " NomeA = ?NOMEA, "
                    sqlIndirizzoS &= " IndirizzoA = ?INDIRIZZOA, "
                    sqlIndirizzoS &= " CittaA = ?CITTAA, "
                    sqlIndirizzoS &= " ProvinciaA = ?PROVINCIAA, "
                    sqlIndirizzoS &= " CapA = ?CAPA, "
                    sqlIndirizzoS &= " TelefonoA = ?TELEFONOA, "
                    If tbFax2.Text <> "" Then
                        sqlIndirizzoS &= " FaxA = ?FAX, "
                    End if
					if tbCellulare2.Text <> "" Then
                        sqlIndirizzoS &= " CellulareA = ?CELL, "
                    End If
                    sqlIndirizzoS &= " Zona = ?ZONA, "
                    sqlIndirizzoS &= " Note = ?NOTE "
                    'sqlIndirizzoS &= " UtentiIndirizziId = '" & tbIndirizzoId.Text.Replace("'", "''") & "' "
                    sqlIndirizzoS &= " WHERE PREDEFINITO = 1 AND UTENTEID=?UTENTIID"

                    cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
                    cmd.Parameters.AddWithValue("?RAGIONESOCIALEA", tbRagioneSocialeA.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?NOMEA", tbNomeA.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?INDIRIZZOA", tbIndirizzo2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?CAPA", tbCap2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?CITTAA", getDdlCittaValue(ddlCitta2).Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?PROVINCIAA", tbProvincia2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?NOTE", tbNote.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?ZONA", tbZona.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?TELEFONOA", tbTelefono2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?CELL", tbCellulare2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?FAX", tbFax2.Text.Replace("'", "''").ToUpper)

                Else
                    'Inserisco un nuovo indirizzo secondario predefinito all'utente

                    sqlIndirizzoS = "INSERT INTO utentiindirizzi "
                    sqlIndirizzoS &= "("
                    sqlIndirizzoS &= " RagioneSocialeA, "
                    sqlIndirizzoS &= "NomeA, "
                    sqlIndirizzoS &= "IndirizzoA, "
                    sqlIndirizzoS &= "CittaA, "
                    sqlIndirizzoS &= "ProvinciaA, "
                    sqlIndirizzoS &= "CapA, "
                    sqlIndirizzoS &= "TelefonoA, "
					if tbFax2.Text <> "" then
						sqlIndirizzoS &= "FaxA, "
					end if
					if tbCellulare2.Text <> "" then
						sqlIndirizzoS &= "CellulareA, "
					end if
                    sqlIndirizzoS &= "Zona, "
                    sqlIndirizzoS &= "Note, "
                    sqlIndirizzoS &= "Predefinito, "
                    sqlIndirizzoS &= "UTENTEID "
                    sqlIndirizzoS &= ")"

                    sqlIndirizzoS &= " VALUES "

                    sqlIndirizzoS &= "("
                    sqlIndirizzoS &= " ?RAGIONESOCIALEA, "
                    sqlIndirizzoS &= " ?NOMEA, "
                    sqlIndirizzoS &= " ?INDIRIZZOA, "
                    sqlIndirizzoS &= " ?CITTAA, "
                    sqlIndirizzoS &= " ?PROVINCIAA, "
                    sqlIndirizzoS &= " ?CAPA, "
                    sqlIndirizzoS &= " ?TELEFONOA, "
                    If tbFax2.Text <> "" Then
                        sqlIndirizzoS &= " ?FAX, "
                    End if
					if tbCellulare2.Text <> "" Then
                        sqlIndirizzoS &= " ?CELL, "
                    End If
                    sqlIndirizzoS &= " ?ZONA, "
                    sqlIndirizzoS &= " ?NOTE, "
                    sqlIndirizzoS &= " 1, "
                    sqlIndirizzoS &= "?UTENTIID"
                    sqlIndirizzoS &= ")"
                    cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
                    cmd.Parameters.AddWithValue("?RAGIONESOCIALEA", tbRagioneSocialeA.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?NOMEA", tbNomeA.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?INDIRIZZOA", tbIndirizzo2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?CAPA", tbCap2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?CITTAA", getDdlCittaValue(ddlCitta2).Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?PROVINCIAA", tbProvincia2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?NOTE", tbNote.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?ZONA", tbZona.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?TELEFONOA", tbTelefono2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?CELL", tbCellulare2.Text.Replace("'", "''").ToUpper)
                    cmd.Parameters.AddWithValue("?FAX", tbFax2.Text.Replace("'", "''").ToUpper)
                End If

                cmd.CommandType = CommandType.Text
                cmd.CommandText = sqlIndirizzoS

                cmd.ExecuteNonQuery()

                conn.Close()

                CaricaDati()

            End If

        Catch ex As Exception

        Finally
            conn.Close()
        End Try

    End Sub

	Protected Sub enable_indirizzoS(ByVal enable As boolean)
	
		Me.tbRagioneSocialeA.Enabled = enable
        Me.tbNomeA.Enabled = enable
        Me.tbIndirizzo2.Enabled = enable
        Me.ddlCitta2.Enabled = enable
        Me.tbProvincia2.Enabled = enable
        Me.tbCap2.Enabled = enable
        Me.tbZona.Enabled = enable
        Me.tbNote.Enabled = enable
        Me.tbTelefono2.Enabled = enable
        Me.tbFax2.Enabled = enable
        Me.tbCellulare2.Enabled = enable
        Me.tbIndirizzoId.Enabled = enable
		
		Dim img As Button = Me.imgModIndirizzoS
		
		If enable Then
			img.ValidationGroup = "registrazione_indirizzoS"
			img.Text = "SALVA"
			img.BackColor=System.Drawing.Color.FromName("green")
		else
			img.ValidationGroup = Nothing
			img.Text = "MODIFICA"
			img.BackColor=System.Drawing.Color.FromName("red")
		End If
	End Sub
	
    'Protected Sub imgModRegistrazione_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs) Handles imgModRegistrazione.Click

    '    Try

    '        Dim CondizioniVendita As CheckBox = Me.AccordionPane5.FindControl("cbCondizioniVendita")
    '        Dim Privacy As CheckBox = Me.AccordionPane5.FindControl("cbPrivacy")

    '        Dim img As ImageButton = Me.AccordionPane5.FindControl("imgModRegistrazione")

    '        If img.ImageUrl = "ico/modify.png" Then

    '            CondizioniVendita.Enabled = True
    '            Privacy.Enabled = True

    '            img.ImageUrl = "ico/save.png"
    '            img.Attributes.Remove("title")
    '            img.Attributes.Add("title", "Salva")
    '            img.AlternateText = "Salva"

    '        ElseIf img.ImageUrl = "ico/save.png" Then

    '            CondizioniVendita.Enabled = False
    '            Privacy.Enabled = False

    '            img.ImageUrl = "ico/modify.png"
    '            img.Attributes.Remove("title")
    '            img.Attributes.Add("title", "Modifica")
    '            img.AlternateText = "Modifica"

    '        End If

    '    Catch ex As Exception

    '    End Try

    'End Sub

    Protected Sub CheckBoxAgevolazione_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles CheckBoxAgevolazione.CheckedChanged
        If Me.CheckBoxAgevolazione.Checked Then
            Me.DropDownListAgevolazione.Enabled = True
            Me.tbEmailIstituzionale.Enabled = True
            Me.RequiredFieldValidator17.Enabled = True
        Else
            Me.DropDownListAgevolazione.Enabled = False
            Me.tbEmailIstituzionale.Enabled = False
            Me.RequiredFieldValidator17.Enabled = False
        End If
    End Sub

	Protected Sub check_vat(ByVal sender As Object, ByVal e As System.EventArgs)
		Me.lblPiva.Text = ""
		riempi_campi_da_piva("IT" , tbPartitaIva.Text)
	End Sub
	
	Protected Sub riempi_campi_da_piva(ByVal countryCode As String, ByVal vat As String)
		try
			Dim test As CheckVat.checkVatPortType = New CheckVat.checkVatPortTypeClient()
			Dim response As CheckVat.checkVatResponse = test.checkVat(New CheckVat.checkVatRequest(countryCode, vat))
			if response.valid Then
				Dim address As String() = response.address.Split(vbLf)
				tbIndirizzo.text = address(0).Trim
				tbCap.text = address(1).Substring(0,5)
				riempi_ddl_citta(tbCap.Text, ddlCitta, tbProvincia, address(1).Substring(6,address(1).Length - 9))
				tbRagioneSociale.text = response.name.Trim
			'Else
			'	tbIndirizzo.text = ""
			'	tbCap.text = ""
			'	riempi_ddl_citta(tbCap.Text, ddlCitta, tbProvincia)
			'	tbRagioneSociale.text = ""
			'	RegularExpressionValidator5.validate
			End If
		Catch ex As Exception
			
		End try
	End Sub
	
    Protected Sub ddlProvinciaNascita_TextChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles ddlProvinciaNascita.TextChanged
        scegliComuniNascita(sender, e)
    End Sub
	
	Protected Sub Province_Bind_Data(ByVal sender As Object, ByVal e As System.EventArgs)
		riempi_text_provincia(getDdlCittaValue(ddlCitta), tbProvincia)
    End Sub
	
	Protected Sub Province_Bind_Data2(ByVal sender As Object, ByVal e As System.EventArgs)
		riempi_text_provincia(getDdlCittaValue(ddlCitta2), tbProvincia2)
    End Sub
	
	Protected Sub Province_Bind_Data3(ByVal sender As Object, ByVal e As System.EventArgs)
		riempi_text_provincia(getDdlCittaValue(ddlCitta2Dest), tbProvincia2Dest)
    End Sub
	
	Protected Sub riempi_text_provincia(ByVal citta As String, ByVal provincia As TextBox)
		If citta <> String.Empty Then
			Dim ds As DataSet = cityRegistry.GetProvinceFromCity(citta)
			provincia.text = ds.Tables(0).Rows(0)("abbreviation").ToString()
		Else
			provincia.text = String.Empty
		End If
    End Sub
	
	Protected Sub City_Bind_Data(ByVal sender As Object, ByVal e As System.EventArgs)
		riempi_ddl_citta(tbCap.Text, ddlCitta, tbProvincia)
    End Sub
	
	Protected Sub City_Bind_Data2(ByVal sender As Object, ByVal e As System.EventArgs)
		riempi_ddl_citta(tbCap2.Text, ddlCitta2, tbProvincia2)
    End Sub
	
	Protected Sub City_Bind_Data3(ByVal sender As Object, ByVal e As System.EventArgs)
		riempi_ddl_citta(tbCap2Dest.Text, ddlCitta2Dest, tbProvincia2Dest)
    End Sub
	
	Protected Sub riempi_ddl_citta(ByVal cap As String, ByVal cittaddl As DropDownList, ByVal provincia As TextBox, Optional ByVal citta As String = "")
		
		Dim ds As DataSet = cityRegistry.GetCitiesFromPostcodeCode(cap)
		ConvertDataSetColumnToUpper(ds, "name_city")
		cittaddl.DataSource = ds.Tables(0)
		cittaddl.DataTextField = ds.Tables(0).Columns("name_city").ToString().ToUpper()
        cittaddl.DataValueField = ds.Tables(0).Columns("name_city").ToString().ToUpper()
		cittaddl.DataBind()
		If citta <> String.Empty Then
			cittaddl.Items(cittaddl.SelectedIndex).Selected=false
			cittaddl.Items.FindByValue(citta).Selected=true
		End If
		citta = String.Empty
		If cittaddl.Items.Count > 0 Then
			citta = cittaddl.Items(cittaddl.SelectedIndex).Text
		End If
		
		riempi_text_provincia(citta, provincia)
    End Sub
	
	Protected Function ConvertDataSetColumnToUpper(ByRef ds As DataSet, ByVal columnName As String) As DataSet
		For Each row As DataRow In ds.Tables(0).Rows
			row(columnName) = row(columnName).ToString().ToUpper()
		Next
		Return ds
	End Function	
		
    Protected Sub Button_genera_codice_fiscale_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles Button_genera_codice_fiscale.Click
        If (Me.Panel_Cod_fiscale.Visible = True) Then
            Me.Button_genera_codice_fiscale.Text = "GENERA CODICE FISCALE"
            If (rboNatiEstero.Checked) Then
                tbCodiceFiscale.Text = calcolaCodiceFiscale(tbNomeCognome.Text, tbRagioneSociale.Text, txtDataNascita.Text, rblSesso.SelectedValue, ddlStatoNascita.SelectedItem.Value)
            Else ' nato in Italia
                tbCodiceFiscale.Text = calcolaCodiceFiscale(tbNomeCognome.Text, tbRagioneSociale.Text, txtDataNascita.Text, rblSesso.SelectedValue, ddlComuneNascita.SelectedItem.Value)
            End If
            Me.Panel_Cod_fiscale.Visible = False
            Me.RequiredFieldValidator19.Enabled = True
            Me.RequiredFieldValidator7.Enabled = True
        Else
            Me.Panel_Cod_fiscale.Visible = True
            Me.Button_genera_codice_fiscale.Text = "<<< GENERA E INSERISCI"
            Me.RequiredFieldValidator19.Enabled = False
            Me.RequiredFieldValidator7.Enabled = False
        End If

    End Sub

    Protected Sub RB_IndirizzoSpedizioneDiverso_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles RB_IndirizzoSpedizioneDiverso.CheckedChanged
        If RB_IndirizzoSpedizioneDiverso.Checked = True Then
			clear_indirizzoSecondario()
            Panel_IndirizzoSecondario.Visible = True
            Panel_IndirizzoSecondario.Enabled = True
        Else
            Panel_IndirizzoSecondario.Visible = False
            Panel_IndirizzoSecondario.Enabled = False

            'Reimposto i valori dei campi impostati precedentemente
            tbRagioneSocialeA.Text = tbRagioneSociale.Text
            tbNomeA.Text = tbNomeCognome.Text
            tbIndirizzo2.Text = tbIndirizzo.Text
            'tbCitta2.Text = ddlCitta.Text
            'tbProvincia2.Text = tbProvincia.Text
            tbCap2.Text = tbCap.Text
			Dim selectedCity As String
			try 
				selectedCity = ddlCitta.SelectedItem.Value
			catch
				selectedCity = String.Empty
			End try
			riempi_ddl_citta(tbCap2.Text, ddlCitta2, tbProvincia2, selectedCity)
            tbTelefono2.Text = tbTelefono.Text
            tbFax2.Text = tbFax.Text
            tbCellulare2.Text = tbCellulare.Text
        End If
    End Sub

    Protected Sub RB_IndirizzoSpedizioneUguale_CheckedChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles RB_IndirizzoSpedizioneUguale.CheckedChanged
        If RB_IndirizzoSpedizioneDiverso.Checked = True Then
			clear_indirizzoSecondario()
            Panel_IndirizzoSecondario.Visible = True
            Panel_IndirizzoSecondario.Enabled = True
        Else
            Panel_IndirizzoSecondario.Visible = False
            Panel_IndirizzoSecondario.Enabled = False

            'Reimposto i valori dei campi impostati precedentemente
            tbRagioneSocialeA.Text = tbRagioneSociale.Text
            tbNomeA.Text = tbNomeCognome.Text
            tbIndirizzo2.Text = tbIndirizzo.Text
            'tbCitta2.Text = ddlCitta.Text
            'tbProvincia2.Text = tbProvincia.Text
            tbCap2.Text = tbCap.Text
			Dim selectedCity As String
			try 
				selectedCity = ddlCitta.SelectedItem.Value
			catch
				selectedCity = String.Empty
			End try
			riempi_ddl_citta(tbCap2.Text, ddlCitta2, tbProvincia2, selectedCity)
            tbTelefono2.Text = tbTelefono.Text
            tbFax2.Text = tbFax.Text
            tbCellulare2.Text = tbCellulare.Text
        End If
    End Sub
	
	Public Sub BindLstDestinazione()

        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim sqlString As String = ""
        Dim dsData As New DataSet

        Try

            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()

            sqlString = "SELECT ID, CONCAT(RAGIONESOCIALEA, ' - ', NOMEA, ' - ',INDIRIZZOA, ', CAP: ', CAPA, ' - ',CITTAA,' (', PROVINCIAA, ')')AS CAMPO FROM utentiindirizzi where UTENTEID = ?UTENTIID Order by Predefinito Desc"

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
            cmd.CommandText = sqlString


            Dim sqlAdp As New MySqlDataAdapter(cmd)
            sqlAdp.Fill(dsData, "utentiindirizzi")

            cmd.Dispose()

            LstDestinazione.Items.Clear()
            LstDestinazione.DataSource = dsData
            LstDestinazione.DataValueField = "ID"
            LstDestinazione.DataTextField = "CAMPO"
            LstDestinazione.DataBind()
			
			enable_mod_destinazione(false, "")

        Catch ex As Exception

        Finally

            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If

        End Try
		If Not LstDestinazione.SelectedItem is Nothing Then
			compila_campi_destinazione(LstDestinazione.SelectedValue)
		 End If
    End Sub
	
	Protected Sub LstDestinazione_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles LstDestinazione.PreRender
		if LstDestinazione.items.count > 0 Then
			Session("DESTINAZIONEALTERNATIVA") = LstDestinazione.SelectedItem.Value
			btnModDest.enabled = true
			if LstDestinazione.items.count > 1 Then
				btnElimDest.enabled = true
			End If
			'Aggiorno i campi Text sottostanti per dar modo all'utente di modificare o inserire una nuova destinazione in modo facile
			
		else
			'clear_destinazione()
		End If
    End Sub
	
	Protected Sub LstDestinazione_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles LstDestinazione.SelectedIndexChanged
        If LstDestinazione.SelectedItem.Value <> "0" Then
            Session("DESTINAZIONEALTERNATIVA") = LstDestinazione.SelectedItem.Value
			compila_campi_destinazione(LstDestinazione.SelectedValue)
        Else
            Session("DESTINAZIONEALTERNATIVA") = 0
        End If
    End Sub
	
	Protected Sub enable_mod_destinazione(ByVal enable As boolean, ByVal insOrMod As String)
		Me.tbRagioneSocialeADest.Enabled = enable
		Me.tbNomeADest.Enabled = enable
		Me.tbIndirizzo2Dest.Enabled = enable
		Me.tbCap2Dest.Enabled = enable
		Me.ddlCitta2Dest.Enabled = enable
		Me.tbProvincia2Dest.Enabled = enable
		Me.tbNoteDest.Enabled = enable
		Me.tbZonaDest.Enabled = enable
		Me.tbTelefono2Dest.Enabled = enable
		CHKPREDEFINITO.Enabled = enable
		
		Me.imgModDestinazione.Visible = Not(enable)
		Me.imgInsDestinazione.Visible = Not(enable)
		
		If enable Then
			if insOrMod = "mod" then
				Me.imgModDestinazione.ValidationGroup = "registrazione_Destinazione"
				Me.PnlBottoniDestinazioneModifica.visible = "True"
			else if insOrMod = "ins" then
				Me.imgInsDestinazione.ValidationGroup = "registrazione_Destinazione"
				Me.PnlBottoniDestinazioneInserisci.visible = "True"
				clear_destinazione()
			end if
		else
			Me.PnlBottoniDestinazioneModifica.visible = "False"
			Me.PnlBottoniDestinazioneInserisci.visible = "False"
			Me.imgModDestinazione.ValidationGroup = Nothing
			Me.imgInsDestinazione.ValidationGroup = Nothing
		End If
		
	End Sub
	
	Protected Sub clear_destinazione()
		Me.tbRagioneSocialeADest.Text = ""
        Me.tbNomeADest.Text = ""
        Me.tbIndirizzo2Dest.Text = ""
        Me.tbCap2Dest.Text = ""
        riempi_ddl_citta(tbCap2Dest.Text, ddlCitta2Dest, tbProvincia2Dest, "")
        Me.tbProvincia2Dest.Text = ""
        Me.tbNoteDest.Text = ""
        Me.tbZonaDest.Text = ""
		Me.tbTelefono2Dest.Text = ""
		CHKPREDEFINITO.Checked = False
	End Sub
	
	Protected Sub clear_indirizzoSecondario()
		Me.tbRagioneSocialeA.Text = ""
        Me.tbNomeA.Text = ""
        Me.tbIndirizzo2.Text = ""
        Me.tbCap2.Text = ""
        riempi_ddl_citta(tbCap2.Text, ddlCitta2, tbProvincia2, "")
        Me.tbProvincia2.Text = ""
        Me.tbNote.Text = ""
        Me.tbZona.Text = ""
		Me.tbTelefono2.Text = ""
		CHKPREDEFINITO.Checked = False
	End Sub
	
    Protected Sub btnAnnullaDestMod_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnAnnullaDestMod.Click
		BindLstDestinazione()
    End Sub
	
	Protected Sub btnAnnullaDestIns_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnAnnullaDestIns.Click
		BindLstDestinazione()
    End Sub
	
	Sub compila_campi_destinazione(ByVal idDestinazione As Integer)
        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim sqlString As String = ""
        Dim dr As MySqlDataReader
        Dim predefinito As Integer = 0

        Try
            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()

            sqlString = "SELECT * FROM utentiindirizzi WHERE (ID=" & idDestinazione & ")"

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text
            cmd.CommandText = sqlString

            dr = cmd.ExecuteReader

            If dr.Read Then
				tbRagioneSocialeADest.Text = get_DB_Field_value(dr,"RagioneSocialeA")
				tbNomeADest.Text = get_DB_Field_value(dr,"NomeA")
				tbIndirizzo2Dest.Text = get_DB_Field_value(dr,"IndirizzoA")
				tbCap2Dest.Text = get_DB_Field_value(dr,"CapA")
				riempi_ddl_citta(tbCap2Dest.Text, ddlCitta2Dest, tbProvincia2Dest, get_DB_Field_value(dr,"CittaA"))
				'tbProvincia2Dest.Text = get_DB_Field_value(dr,"ProvinciaA")
				tbZonaDest.Text = get_DB_Field_value(dr,"Zona")
				tbTelefono2Dest.Text = get_DB_Field_value(dr,"TelefonoA")
				tbNoteDest.Text = get_DB_Field_value(dr,"Note")
				If get_DB_Field_value(dr,"Predefinito") = "1" Then
					CHKPREDEFINITO.Checked = True
				Else
					CHKPREDEFINITO.Checked = False
				End If
            End If

            dr.Close()
            conn.Close()

        Catch ex As Exception

        Finally

            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If

        End Try
    End Sub
	
	Function get_DB_Field_value(ByVal dr As MySqlDataReader, ByVal fieldName As String) As String
		if isDBNull(dr.Item(fieldName)) Then
			return ""
		Else
			return dr.Item(fieldName)
		End If
	End Function
	
	Protected Sub btnSalvaDest_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnSalvaDest.Click

        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim sqlString As String = ""
        Dim dsData As New DataSet
		Dim sqlStringPredefinitoField As String = ""
		Dim sqlStringPredefinitoValue As String = ""
		
        Try

            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text

			If CHKPREDEFINITO.Checked Then
                sqlString = "UPDATE utentiindirizzi SET Predefinito=0 WHERE UtenteId=?UTENTIID"
                cmd.CommandText = sqlString
                cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
                cmd.ExecuteNonQuery()
				
				sqlStringPredefinitoField = "    , PREDEFINITO "
				sqlStringPredefinitoValue = ", 1"
			'Else If LstDestinazione.items(0).value = 0 And LstDestinazione.items.count = 1 Then
			Else If LstDestinazione.items.count = 0 Then
				sqlStringPredefinitoField = "    , PREDEFINITO "
				sqlStringPredefinitoValue = ", 1"
			End If

			sqlString = " INSERT INTO utentiindirizzi "
            sqlString &= " ("
            sqlString &= "      UTENTEID, "
            sqlString &= "      RAGIONESOCIALEA, "
            sqlString &= "      NOMEA, "
            sqlString &= "      INDIRIZZOA, "
            sqlString &= "      CAPA, "
            sqlString &= "      CITTAA, "
            sqlString &= "      PROVINCIAA, "
            sqlString &= "      NOTE, "
			sqlString &= "      TELEFONOA, "
            sqlString &= "      ZONA "
            sqlString &= sqlStringPredefinitoField
            sqlString &= " )"
            sqlString &= " VALUES "
            sqlString &= " ("
            sqlString &= "  ?UTENTIID, "
            sqlString &= "  ?RAGIONESOCIALEA, "
            sqlString &= "  ?NOMEA,"
            sqlString &= "  ?INDIRIZZOA, "
            sqlString &= "  ?CAPA, "
            sqlString &= "  ?CITTAA, "
            sqlString &= "  ?PROVINCIAA, "
            sqlString &= "  ?NOTE, "
            sqlString &= "  ?TELEFONOA, "
            sqlString &= "  ?ZONA"
            sqlString &= sqlStringPredefinitoValue
			sqlString &= " )"

            cmd.CommandText = sqlString
            cmd.Parameters.AddWithValue("?UTENTIID", Session("UTENTIID"))
            cmd.Parameters.AddWithValue("?RAGIONESOCIALEA", Me.tbRagioneSocialeADest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?NOMEA", Me.tbNomeADest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?INDIRIZZOA", Me.tbIndirizzo2Dest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?CAPA", Me.tbCap2Dest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?CITTAA", getDdlCittaValue(Me.ddlCitta2Dest).Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?PROVINCIAA", Me.tbProvincia2Dest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?NOTE", Me.tbNoteDest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?ZONA", Me.tbZonaDest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?TELEFONOA", Me.tbTelefono2Dest.Text.Replace("'", "''").ToUpper)
            cmd.ExecuteNonQuery()

            cmd.Dispose()

            BindLstDestinazione()

        Catch ex As Exception
		
        Finally

            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If

        End Try

    End Sub
	
	
    Protected Sub btnElimDest_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnElimDest.Click
        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim sqlString As String = ""
        Dim dsData As New DataSet

		if LstDestinazione.Items.Count>1 Then
			Try
				conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
				conn.Open()

				cmd.Connection = conn
				cmd.CommandType = CommandType.Text

                sqlString = "SELECT * FROM utentiindirizzi WHERE Id=?destinazione"
                cmd.CommandText = sqlString
                cmd.Parameters.AddWithValue("?destinazione", LstDestinazione.SelectedValue)
                Dim dr As MySqlDataReader = cmd.ExecuteReader()
				dr.Read()
				Dim predefinito As Integer = dr.item("predefinito")
				dr.close()

                sqlString = "DELETE FROM utentiindirizzi WHERE Id=?destinazione"
                cmd.CommandText = sqlString
                cmd.Parameters.AddWithValue("?destinazione", LstDestinazione.SelectedValue)
                cmd.ExecuteNonQuery()
				
				if predefinito = 1 Then
                    sqlString = "UPDATE utentiindirizzi SET Predefinito=1 WHERE UtenteId=?UtenteId ORDER BY Id DESC LIMIT 1"
                    cmd.CommandText = sqlString
                    cmd.Parameters.AddWithValue("?UtenteId", Session("UTENTIID"))
                    cmd.ExecuteNonQuery()
				End If
				
				cmd.Dispose()

				BindLstDestinazione()

			Catch ex As Exception

			Finally

				If conn.State = ConnectionState.Open Then
					conn.Close()
					conn.Dispose()
				End If

			End Try
		End If
    End Sub
	
	Protected Sub btnModDest_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnModDest.Click
        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim sqlString As String = ""
        Dim dsData As New DataSet
		Dim sqlStringPredefinito As String = ""
		
        Try
            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text

			If CHKPREDEFINITO.Checked Then
                sqlString = "UPDATE utentiindirizzi SET Predefinito=0 WHERE UtenteId=?UtenteId"
                cmd.CommandText = sqlString
                cmd.Parameters.AddWithValue("?UtenteId", Session("UTENTIID"))
                cmd.ExecuteNonQuery()
				
				sqlStringPredefinito = "    , PREDEFINITO= 1 " 
			Else
				if LstDestinazione.items.count = 0 Then
					sqlStringPredefinito = "    , PREDEFINITO= 1 "
				else
					sqlStringPredefinito = "    , PREDEFINITO= 0 " 
				end if
			End If
			
            sqlString = " UPDATE utentiindirizzi SET "
            sqlString &= "      RAGIONESOCIALEA= ?RAGIONESOCIALEA, "
            sqlString &= "      NOMEA= ?NOMEA, "
            sqlString &= "      INDIRIZZOA= ?INDIRIZZOA, "
            sqlString &= "      CAPA= ?CAPA, "
            sqlString &= "      CITTAA= ?CITTAA, "
            sqlString &= "      PROVINCIAA= ?PROVINCIAA, "
            sqlString &= "      NOTE= ?NOTE, "
            sqlString &= "      ZONA= ?ZONA, "
            sqlString &= "      TELEFONOA= ?TELEFONOA "
            sqlString &= sqlStringPredefinito
            sqlString &= "  WHERE Id=?destinazione"

            cmd.CommandText = sqlString
            cmd.Parameters.AddWithValue("?RAGIONESOCIALEA", Me.tbRagioneSocialeADest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?NOMEA", Me.tbNomeADest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?INDIRIZZOA", Me.tbIndirizzo2Dest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?CAPA", Me.tbCap2Dest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?CITTAA", getDdlCittaValue(Me.ddlCitta2Dest).Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?PROVINCIAA", Me.tbProvincia2Dest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?NOTE", Me.tbNoteDest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?ZONA", Me.tbZonaDest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?TELEFONOA", Me.tbTelefono2Dest.Text.Replace("'", "''").ToUpper)
            cmd.Parameters.AddWithValue("?destinazione", LstDestinazione.SelectedValue)
            cmd.ExecuteNonQuery()

            If CHKPREDEFINITO.Checked = false Then
                sqlString = "UPDATE utentiindirizzi SET Predefinito=1 WHERE UtenteId=?utenteId ORDER BY Id DESC LIMIT 1"
                cmd.CommandText = sqlString
                cmd.Parameters.AddWithValue("?utenteId", Session("UTENTIID"))
                cmd.ExecuteNonQuery()
			End If
			
            cmd.Dispose()

            BindLstDestinazione()

        Catch ex As Exception

        Finally

            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If

        End Try
    End Sub
	
	Protected Sub enable_mod_panel(ByVal panel As Panel, Optional ByVal insOrMod As String = "")
		CaricaDati()
		enable_IndirizzoP(False)
		enable_Accesso(False)
		enable_FatturaElettronica(False)
		enable_mod_destinazione(False, "")
		Select Case panel
			Case Panel.FatturaElettronica
				BindLstDestinazione()
				enable_FatturaElettronica(True)
			Case Panel.Accesso
				BindLstDestinazione()
            Case Panel.Fatturazione
				BindLstDestinazione()
				enable_IndirizzoP(True)
			Case Panel.Spedizione
				enable_mod_destinazione(True, insOrMod)
			Case Else
				enable_IndirizzoP(False)
				BindLstDestinazione()
		End Select
	End Sub
End Class
