Option Strict On
Option Explicit On

Imports System
Imports System.Globalization
Imports System.IO
Imports System.Security.Cryptography
Imports System.Text

' DPAPI-SECRET-CORE-1A. Prova del nucleo comune del deposito protetto (App_Code\KeepStoreDpapiSecretDeposit.vb) e del deposito e-mail che gli delega
' (App_Code\EmailCredentialStore.vb), compilati con questo file da Tools\Test-KeepStoreDpapiSecretDeposit.ps1. Gli attesi sono scritti a mano: i vettori di entropia
' vengono dalla formula storica SHA256(UTF8("KeepStore.EmailCredential.v1|" & riferimento)) calcolata fuori dal codice, e la classe HistoricalEmailEnvelope e una COPIA
' LETTERALE del formato storico, usata solo come oracolo (vecchio -> nuovo e nuovo -> vecchio). Nessun segreto reale: solo valori sintetici in cartelle temporanee.
' Modi: senza argomenti = casi unitari; "readfile <radice> <webroot> <riferimento> <identita> <azienda> <scopo> <segreto hex atteso>" = lettura dal deposito e-mail;
' "protect <riferimento> <segreto hex> <file>" = scrittura con ProtectForFixture (per la prova incrociata con lo script PowerShell).
Public Module KeepStoreDpapiSecretDepositHarness
    Private failures As Integer = 0
    Private checks As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        checks += 1
        If ok Then
            Console.WriteLine("ok " & name)
        Else
            failures += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Hex(ByVal bytes As Byte()) As String
        If bytes Is Nothing Then Return "<null>"
        Dim sb As New StringBuilder()
        For Each b As Byte In bytes
            sb.Append(b.ToString("x2", CultureInfo.InvariantCulture))
        Next
        Return sb.ToString()
    End Function

    Private Function FromHex(ByVal text As String) As Byte()
        Dim result(text.Length \ 2 - 1) As Byte
        For i As Integer = 0 To result.Length - 1
            result(i) = Byte.Parse(text.Substring(i * 2, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture)
        Next
        Return result
    End Function

    Private Function SameBytes(ByVal a As Byte(), ByVal b As Byte()) As Boolean
        If a Is Nothing OrElse b Is Nothing OrElse a.Length <> b.Length Then Return False
        For i As Integer = 0 To a.Length - 1
            If a(i) <> b(i) Then Return False
        Next
        Return True
    End Function

    ' Oracolo: il formato storico del deposito e-mail, copiato letteralmente (non chiama il codice in prova).
    Private NotInheritable Class HistoricalEmailEnvelope
        Private Shared ReadOnly HeaderBytes As Byte() = Encoding.ASCII.GetBytes("KSEMAIL1")

        Private Shared Function Entropy(ByVal reference As String) As Byte()
            Using digest As SHA256 = SHA256.Create()
                Return digest.ComputeHash(Encoding.UTF8.GetBytes("KeepStore.EmailCredential.v1|" & Convert.ToString(reference)))
            End Using
        End Function

        Public Shared Function Protect(ByVal secret As Byte(), ByVal reference As String) As Byte()
            Dim protectedBytes As Byte() = ProtectedData.Protect(secret, Entropy(reference), DataProtectionScope.LocalMachine)
            Dim envelope(HeaderBytes.Length + protectedBytes.Length - 1) As Byte
            Buffer.BlockCopy(HeaderBytes, 0, envelope, 0, HeaderBytes.Length)
            Buffer.BlockCopy(protectedBytes, 0, envelope, HeaderBytes.Length, protectedBytes.Length)
            Return envelope
        End Function

        Public Shared Function Unprotect(ByVal envelope As Byte(), ByVal reference As String) As Byte()
            Dim protectedBytes(envelope.Length - HeaderBytes.Length - 1) As Byte
            Buffer.BlockCopy(envelope, HeaderBytes.Length, protectedBytes, 0, protectedBytes.Length)
            Return ProtectedData.Unprotect(protectedBytes, Entropy(reference), DataProtectionScope.LocalMachine)
        End Function
    End Class

    Private Function ReadState(ByVal store As DpapiEmailCredentialStore, ByVal reference As String, ByVal identity As String, ByVal aziendaId As Integer, ByVal purpose As String, ByRef secret As String) As String
        secret = Nothing
        Using result As EmailCredentialReadResult = store.Read(reference, identity, aziendaId, purpose)
            If result.State = EmailCredentialState.Found Then
                secret = result.UseSecret(Function(s As String) s)
            End If
            Return result.State.ToString() & "/" & result.Code
        End Using
    End Function

    Private Function ThrowsArgument(ByVal action As Action) As Boolean
        Try
            action()
            Return False
        Catch ex As ArgumentException
            Return True
        End Try
    End Function

    Public Function Main(ByVal args As String()) As Integer
        If args IsNot Nothing AndAlso args.Length > 0 Then Return RunMode(args)

        Dim identity As String = String.Concat(Enumerable_Repeat("ab", 32))
        Dim reference As String = "dpapi-v1:" & identity & ":1:TRANSACTIONAL:" & String.Concat(Enumerable_Repeat("cd", 16))
        Dim reference7 As String = "dpapi-v1:" & identity & ":7:MARKETING:" & String.Concat(Enumerable_Repeat("ef", 16))
        Dim email As KeepStoreDpapiSecretDomain = KeepStoreDpapiSecretDomain.ForEmailCredential()

        ' --- dominio ---
        Check(Encoding.ASCII.GetString(email.Header) = "KSEMAIL1" AndAlso email.Label = "KeepStore.EmailCredential.v1", "dominio e-mail: header e etichetta storici")
        Dim h As Byte() = email.Header
        h(0) = 0
        Check(Encoding.ASCII.GetString(email.Header) = "KSEMAIL1", "dominio: l'header esposto e una copia")
        Check(KeepStoreDpapiSecretDomain.Create("KSTEST01", "KeepStore.Test.Deposit.v2").Label = "KeepStore.Test.Deposit.v2", "dominio: etichetta valida accettata")
        Dim badLabels As String() = New String() {"KeepStore.EmailCredential.v1|x", "KeepStore.Email|Credential.v1", "KeepStore.|.v1","KeepStore.EmailCredential", "keepstore.EmailCredential.v1", "KeepStore..v1", "KeepStore.v1", "", "KeepStore.Email Credential.v1",
                                                  "KeepStore.EmailCredential.v1 ", "KeepStore.EmailCredential.v", "KeepStore.EmailCredential.vX", "KeepStore.Email" & ChrW(232) & ".v1", "KeepStore.EmailCredential.v1" & vbLf}
        Dim allBadLabels As Boolean = True
        For Each l As String In badLabels
            Dim captured As String = l
            If Not ThrowsArgument(Sub() KeepStoreDpapiSecretDomain.Create("KSTEST01", captured)) Then allBadLabels = False
        Next
        Check(allBadLabels AndAlso ThrowsArgument(Sub() KeepStoreDpapiSecretDomain.Create("KSTEST01", Nothing)), "dominio: etichette con separatore, senza versione o malformate rifiutate")
        Check(ThrowsArgument(Sub() KeepStoreDpapiSecretDomain.Create("KSEMAIL", "KeepStore.Test.v1")) AndAlso ThrowsArgument(Sub() KeepStoreDpapiSecretDomain.Create("KSEMAIL12", "KeepStore.Test.v1")) AndAlso
              ThrowsArgument(Sub() KeepStoreDpapiSecretDomain.Create("KSEMAI" & ChrW(232) & "1", "KeepStore.Test.v1")) AndAlso ThrowsArgument(Sub() KeepStoreDpapiSecretDomain.Create(Nothing, "KeepStore.Test.v1")), "dominio: header diverso da 8 byte ASCII rifiutato")

        ' --- entropia: vettori storici esatti (anche con spazio o a-capo finale: il riferimento non si normalizza) ---
        Check(Hex(KeepStoreDpapiSecretDeposit.ComputeEntropy(email, reference)) = "686af790c7741026fcf7425fac67d61656d343e96f2c179073a43b8f8c4e303b", "entropia: vettore storico, riferimento normale")
        Check(Hex(KeepStoreDpapiSecretDeposit.ComputeEntropy(email, reference & " ")) = "8a96fc6c253da8990255a684eb9d43b2d2a29e694a5f25380c82760fb7e6b36b", "entropia: vettore storico, spazio finale non tolto")
        Check(Hex(KeepStoreDpapiSecretDeposit.ComputeEntropy(email, reference & vbLf)) = "8bd0f14c5d0f384587c3b30685c2f1adf25b79cd8affb11b870e9cdfea954e14", "entropia: vettore storico, a-capo finale non tolto")
        Check(Hex(KeepStoreDpapiSecretDeposit.ComputeEntropy(email, reference7)) = "59ae22a15a9b68fc295eb1192167bfd20ae52350d5e14a555227021a1c245115", "entropia: vettore storico, altra azienda e scopo")
        Dim other As KeepStoreDpapiSecretDomain = KeepStoreDpapiSecretDomain.Create("KSEMAIL1", "KeepStore.EmailCredential.v2")
        Check(Not SameBytes(KeepStoreDpapiSecretDeposit.ComputeEntropy(other, reference), KeepStoreDpapiSecretDeposit.ComputeEntropy(email, reference)), "entropia: etichetta diversa, entropia diversa")

        ' --- protezione e lettura dell'envelope ---
        Dim secret As Byte() = Encoding.UTF8.GetBytes("synthetic-value-1")
        Dim envelope As Byte() = KeepStoreDpapiSecretDeposit.Protect(email, secret, reference)
        Check(Encoding.ASCII.GetString(envelope, 0, 8) = "KSEMAIL1" AndAlso envelope.Length > 8 AndAlso Encoding.UTF8.GetString(envelope).IndexOf("synthetic-value-1", StringComparison.Ordinal) < 0, "envelope: header in testa, nessun segreto in chiaro")
        Dim clear As Byte() = Nothing
        Check(KeepStoreDpapiSecretDeposit.Unprotect(email, envelope, reference, clear) = KeepStoreDpapiUnprotectStatus.Ok AndAlso SameBytes(clear, secret), "envelope: andata e ritorno")
        Dim clear2 As Byte() = Nothing
        KeepStoreDpapiSecretDeposit.Unprotect(email, envelope, reference, clear2)
        If clear IsNot Nothing Then clear(0) = 0
        Check(clear2 IsNot Nothing AndAlso Not Object.ReferenceEquals(clear, clear2) AndAlso clear2(0) = secret(0), "envelope: ogni lettura restituisce un buffer nuovo del chiamante")
        Dim tmp As Byte() = Nothing
        Check(KeepStoreDpapiSecretDeposit.Unprotect(email, envelope, reference & " ", tmp) = KeepStoreDpapiUnprotectStatus.DpapiInvalid AndAlso tmp Is Nothing, "envelope: contesto diverso di un carattere = DPAPI non valido")
        Check(KeepStoreDpapiSecretDeposit.Unprotect(other, envelope, reference, tmp) = KeepStoreDpapiUnprotectStatus.DpapiInvalid AndAlso tmp Is Nothing, "envelope: stesso header, etichetta diversa = DPAPI non valido")
        Dim otherHeader As KeepStoreDpapiSecretDomain = KeepStoreDpapiSecretDomain.Create("KSOTHER1", "KeepStore.EmailCredential.v1")
        Check(KeepStoreDpapiSecretDeposit.Unprotect(otherHeader, envelope, reference, tmp) = KeepStoreDpapiUnprotectStatus.FormatInvalid AndAlso tmp Is Nothing, "envelope: header diverso = formato non valido")
        Check(KeepStoreDpapiSecretDeposit.Unprotect(email, Encoding.ASCII.GetBytes("KSEMAIL1"), reference, tmp) = KeepStoreDpapiUnprotectStatus.FormatInvalid AndAlso
              KeepStoreDpapiSecretDeposit.Unprotect(email, Encoding.ASCII.GetBytes("KSEMAI"), reference, tmp) = KeepStoreDpapiUnprotectStatus.FormatInvalid AndAlso
              KeepStoreDpapiSecretDeposit.Unprotect(email, Nothing, reference, tmp) = KeepStoreDpapiUnprotectStatus.FormatInvalid, "envelope: lungo quanto l'header, piu corto o assente = formato non valido")
        Dim garbage As Byte() = Encoding.ASCII.GetBytes("KSEMAIL1xxxxxxxxxxxxxxxxxxxx")
        Check(KeepStoreDpapiSecretDeposit.Unprotect(email, garbage, reference, tmp) = KeepStoreDpapiUnprotectStatus.DpapiInvalid, "envelope: dati dopo l'header non DPAPI = DPAPI non valido")
        Check(KeepStoreDpapiSecretDeposit.Unprotect(email, HistoricalEmailEnvelope.Protect(New Byte() {65, 0, 66}, reference), reference, tmp) = KeepStoreDpapiUnprotectStatus.PayloadInvalid AndAlso tmp Is Nothing, "envelope: payload con byte 0 = non valido")
        Check(KeepStoreDpapiSecretDeposit.Unprotect(email, HistoricalEmailEnvelope.Protect(New Byte() {}, reference), reference, tmp) = KeepStoreDpapiUnprotectStatus.PayloadInvalid AndAlso tmp Is Nothing, "envelope: payload vuoto = non valido")
        Check(ThrowsArgument(Sub() KeepStoreDpapiSecretDeposit.Protect(email, New Byte() {}, reference)) AndAlso ThrowsArgument(Sub() KeepStoreDpapiSecretDeposit.Protect(email, Nothing, reference)), "protezione: segreto vuoto rifiutato")

        ' --- compatibilita con il formato storico, nei due sensi ---
        Dim oldEnvelope As Byte() = HistoricalEmailEnvelope.Protect(secret, reference)
        Check(KeepStoreDpapiSecretDeposit.Unprotect(email, oldEnvelope, reference, tmp) = KeepStoreDpapiUnprotectStatus.Ok AndAlso SameBytes(tmp, secret), "compatibilita: envelope storico letto dal nucleo")
        Check(SameBytes(HistoricalEmailEnvelope.Unprotect(DpapiEmailCredentialStore.ProtectForFixture(secret, reference), reference), secret), "compatibilita: envelope del nuovo ProtectForFixture letto dal formato storico")

        ' --- deposito e-mail: stessi esiti e precedenze di prima ---
        Dim baseDir As String = Path.Combine(Path.GetTempPath(), "KsDpapiCore-" & Guid.NewGuid().ToString("N"))
        Dim root As String = Path.Combine(baseDir, "root")
        Dim web As String = Path.Combine(baseDir, "web")
        Directory.CreateDirectory(root)
        Directory.CreateDirectory(web)
        Try
            Dim store As New DpapiEmailCredentialStore(root, web)
            Dim parts As EmailCredentialReferenceParts = Nothing
            DpapiEmailCredentialStore.TryParseReference(reference, parts)
            Dim credentialPath As String = DpapiEmailCredentialStore.BuildCredentialPath(root, parts)
            Dim value As String = Nothing
            Check(ReadState(store, reference, identity, 1, "TRANSACTIONAL", value) = "Missing/CREDENTIAL_FILE_MISSING", "deposito: file assente")
            Check(ReadState(store, reference, String.Concat(Enumerable_Repeat("ba", 32)), 1, "TRANSACTIONAL", value) = "Invalid/CREDENTIAL_SCOPE_MISMATCH", "deposito: ambito diverso con file assente = ambito, non file")
            Check(ReadState(store, "dpapi-v1:xyz", identity, 1, "TRANSACTIONAL", value) = "Invalid/CREDENTIAL_REFERENCE_INVALID", "deposito: riferimento non valido")
            Directory.CreateDirectory(Path.GetDirectoryName(credentialPath))
            File.WriteAllBytes(credentialPath, HistoricalEmailEnvelope.Protect(Encoding.UTF8.GetBytes("synthetic-value-2"), reference))
            Check(ReadState(store, reference, identity, 1, "TRANSACTIONAL", value) = "Found/CREDENTIAL_FOUND" AndAlso value = "synthetic-value-2", "deposito: envelope storico letto")
            Check(ReadState(store, reference & " ", identity, 1, "TRANSACTIONAL", value) = "Invalid/CREDENTIAL_DPAPI_INVALID", "deposito: riferimento con spazio finale = DPAPI non valido, come prima")
            Check(ReadState(New DpapiEmailCredentialStore(root, baseDir), reference, identity, 1, "TRANSACTIONAL", value) = "Unavailable/CREDENTIAL_ROOT_NOT_EXTERNAL", "deposito: radice dentro la webroot")
            File.WriteAllBytes(credentialPath, Encoding.ASCII.GetBytes("KSEMAIL1"))
            Check(ReadState(store, reference, identity, 1, "TRANSACTIONAL", value) = "Invalid/CREDENTIAL_FORMAT_INVALID", "deposito: file lungo quanto l'header")
            File.WriteAllBytes(credentialPath, Encoding.ASCII.GetBytes("KSEMAIL1xxxxxxxxxxxxxxxx"))
            Check(ReadState(store, reference, identity, 1, "TRANSACTIONAL", value) = "Invalid/CREDENTIAL_DPAPI_INVALID", "deposito: dati non DPAPI")
            File.WriteAllBytes(credentialPath, HistoricalEmailEnvelope.Protect(New Byte() {65, 0, 66}, reference))
            Check(ReadState(store, reference, identity, 1, "TRANSACTIONAL", value) = "Invalid/CREDENTIAL_PAYLOAD_INVALID", "deposito: payload con byte 0")
            File.WriteAllBytes(credentialPath, DpapiEmailCredentialStore.ProtectForFixture(Encoding.UTF8.GetBytes("synthetic-value-3"), reference))
            Check(ReadState(store, reference, identity, 1, "TRANSACTIONAL", value) = "Found/CREDENTIAL_FOUND" AndAlso value = "synthetic-value-3", "deposito: envelope nuovo letto")
        Finally
            Try
                Directory.Delete(baseDir, True)
            Catch
            End Try
        End Try

        Console.WriteLine("DPAPI_SECRET_CORE checks=" & checks.ToString(CultureInfo.InvariantCulture) & " failures=" & failures.ToString(CultureInfo.InvariantCulture))
        Return If(failures = 0, 0, 1)
    End Function

    Private Function Enumerable_Repeat(ByVal text As String, ByVal count As Integer) As String()
        Dim result(count - 1) As String
        For i As Integer = 0 To count - 1
            result(i) = text
        Next
        Return result
    End Function

    Private Function RunMode(ByVal args As String()) As Integer
        Try
            If args(0) = "readfile" AndAlso args.Length = 8 Then
                Dim store As New DpapiEmailCredentialStore(args(1), args(2))
                Dim value As String = Nothing
                Dim state As String = ReadState(store, args(3), args(4), Integer.Parse(args(5), CultureInfo.InvariantCulture), args(6), value)
                Dim expected As String = Encoding.UTF8.GetString(FromHex(args(7)))
                Console.WriteLine("STATE=" & state & " MATCH=" & (value IsNot Nothing AndAlso value = expected).ToString())
                Return 0
            End If
            If args(0) = "protect" AndAlso args.Length = 4 Then
                File.WriteAllBytes(args(3), DpapiEmailCredentialStore.ProtectForFixture(FromHex(args(2)), args(1)))
                Console.WriteLine("PROTECTED")
                Return 0
            End If
            Console.WriteLine("MODE_INVALID")
            Return 2
        Catch ex As Exception
            Console.WriteLine("MODE_ERROR " & ex.GetType().Name)
            Return 3
        End Try
    End Function
End Module
