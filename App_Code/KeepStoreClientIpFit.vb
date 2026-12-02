Imports System
Imports System.Globalization

' REGISTRATION-IP-LENGTH-1A. Quale IP salvare in registrazione (routine Newlogin, parametro parUltimoIp): l'indirizzo intero se ci sta, altrimenti nessuno.
' La capacita la dichiara il database (information_schema.PARAMETERS): 15 sui database non ancora allineati, 45 dopo l'allineamento.
' Mai troncare: un IP tagliato e falso. Funzioni pure, provate da Tools/Test-NewsletterRegistration.ps1.
Public NotInheritable Class KeepStoreClientIpFit
    ' Capacita sconosciuta (nessuna riga, NULL, errore di lettura): quella storica del parametro.
    Public Const UnknownCapacity As Integer = 15
    ' Colonna login.UltimoIp (anche LoginAccessAuditRecorder scrive al massimo 45 caratteri).
    Public Const ColumnCapacity As Integer = 45

    Private Sub New()
    End Sub

    Public Shared Function EffectiveCapacity(ByVal declared As Object) As Integer
        If declared Is Nothing OrElse Convert.IsDBNull(declared) Then
            Return UnknownCapacity
        End If
        Dim value As Long
        If Not Long.TryParse(Convert.ToString(declared, CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, value) OrElse value <= 0 Then
            Return UnknownCapacity
        End If
        Return CInt(Math.Min(value, CLng(ColumnCapacity)))
    End Function

    ' Nothing = salvare NULL.
    Public Shared Function Fit(ByVal normalizedIp As String, ByVal capacity As Integer) As String
        If String.IsNullOrEmpty(normalizedIp) OrElse capacity <= 0 Then
            Return Nothing
        End If
        If normalizedIp.Length > capacity OrElse normalizedIp.Length > ColumnCapacity Then
            Return Nothing
        End If
        Return normalizedIp
    End Function
End Class
