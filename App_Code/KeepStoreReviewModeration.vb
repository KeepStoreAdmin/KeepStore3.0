Option Strict On
Option Explicit On

Imports System
Imports System.Configuration

' REVIEW-MODERATION-1A. Recensioni con voto basso in attesa di approvazione, dietro un interruttore spento di partenza.
' articoli_recensioni.Approvata: 0 = in attesa, 1 = pubblicata, 2 = nascosta (la scrive solo il gestionale). Il sito mostra solo 1.
' Interruttore in appSettings.config: assente, vuoto o false = spento, tutto esce subito. Qualunque altro valore, anche scritto male,
' vale acceso: un errore di scrittura trattiene una recensione, non la pubblica. Accenderlo solo quando il gestionale puo approvare.
' Il valore deve essere lo stesso su tutti i siti dello stesso database: le recensioni sono dell'articolo, non dell'azienda.
Public NotInheritable Class KeepStoreReviewModeration
    Private Sub New()
    End Sub

    Public Const EnabledSettingName As String = "KeepStore.ReviewModeration.Enabled"
    Public Const StatusPending As Integer = 0
    Public Const StatusPublished As Integer = 1
    ' Voti bassi: 1 e 2 stelle. Se cambia, cambia anche FormNote.
    Public Const LowRatingMax As Integer = 2

    Public Shared Function IsEnabledText(ByVal text As String) As Boolean
        Dim value As String = If(text, String.Empty).Trim()
        Return value.Length > 0 AndAlso Not String.Equals(value, "false", StringComparison.OrdinalIgnoreCase)
    End Function

    Public Shared Function IsEnabled() As Boolean
        Try
            Return IsEnabledText(ConfigurationManager.AppSettings(EnabledSettingName))
        Catch
            Return True
        End Try
    End Function

    Public Shared Function StatusForNew(ByVal enabled As Boolean, ByVal rating As Integer) As Integer
        Return If(enabled AndAlso rating <= LowRatingMax, StatusPending, StatusPublished)
    End Function

    ' Dipende dallo stato scritto, cosi il messaggio non puo contraddirlo.
    Public Shared Function ThanksText(ByVal status As Integer) As String
        If status = StatusPublished Then Return "Grazie, la recensione è stata salvata su KeepStore."
        Return "Grazie! La tua recensione è in attesa di approvazione."
    End Function

    Public Shared Function FormNote(ByVal enabled As Boolean) As String
        If enabled Then Return "Le recensioni con 1 o 2 stelle vengono controllate da noi prima di essere pubblicate. Le altre sono pubblicate subito."
        Return "La recensione viene salvata su KeepStore, verificata con controlli anti-spam e pubblicata nella scheda prodotto."
    End Function

    Public Shared Function EmptyText(ByVal enabled As Boolean) As String
        If enabled Then Return "Non ci sono ancora recensioni pubblicate per questo prodotto."
        Return "Non ci sono ancora recensioni per questo prodotto. Puoi essere il primo a lasciare una valutazione utile agli altri clienti."
    End Function
End Class
