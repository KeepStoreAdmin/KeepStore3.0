Imports System
Imports System.Security.Cryptography
Imports System.Web

Public NotInheritable Class CatalogAsyncCartExecutionResult
    Public Property IsComplete As Boolean
    Public Property Success As Boolean
    Public Property ArticleId As Integer
    Public Property TCId As Integer
    Public Property ProductName As String
End Class

Public NotInheritable Class CatalogAsyncCartSupport
    Private Const CsrfSessionKey As String = "KeepStore:CatalogAsyncCart:Csrf"
    Private Const ExecutionContextKey As String = "KeepStore:CatalogAsyncCart:Execution"

    Private Sub New()
    End Sub

    Public Shared Function GetOrCreateCsrfToken(ByVal context As HttpContext) As String
        If context Is Nothing OrElse context.Session Is Nothing Then Return String.Empty

        Dim current As String = Convert.ToString(context.Session(CsrfSessionKey))
        If Not String.IsNullOrWhiteSpace(current) Then Return MaskToken(current)

        Dim tokenBytes(31) As Byte
        Using generator As RandomNumberGenerator = RandomNumberGenerator.Create()
            generator.GetBytes(tokenBytes)
        End Using

        current = Convert.ToBase64String(tokenBytes)
        context.Session(CsrfSessionKey) = current
        Return MaskToken(current)
    End Function

    ' SERVER-COMPRESSION-1B (BREACH): the session secret never reaches the page. Each emission is
    ' base64url(mask(32 random bytes) || mask XOR secret), different every time; validation unmasks it.
    ' Only the masked form is accepted (exactly MaskedTokenLength characters of the base64url alphabet).
    Private Const MaskedTokenLength As Integer = 86

    Private Shared Function MaskToken(ByVal secret As String) As String
        Dim secretBytes As Byte() = DecodeSecret(secret)
        If secretBytes Is Nothing Then Return String.Empty
        Dim buffer(63) As Byte
        Using generator As RandomNumberGenerator = RandomNumberGenerator.Create()
            generator.GetBytes(buffer, 0, 32)
        End Using
        For index As Integer = 0 To 31
            buffer(32 + index) = buffer(index) Xor secretBytes(index)
        Next
        Return Convert.ToBase64String(buffer).TrimEnd("="c).Replace("+"c, "-"c).Replace("/"c, "_"c)
    End Function

    Private Shared Function DecodeSecret(ByVal secret As String) As Byte()
        If String.IsNullOrEmpty(secret) Then Return Nothing
        Try
            Dim bytes As Byte() = Convert.FromBase64String(secret)
            If bytes.Length <> 32 Then Return Nothing
            Return bytes
        Catch
            Return Nothing
        End Try
    End Function

    Public Shared Function ValidateCsrfToken(ByVal context As HttpContext, ByVal suppliedToken As String) As Boolean
        If context Is Nothing OrElse context.Session Is Nothing Then Return False

        Dim secretBytes As Byte() = DecodeSecret(Convert.ToString(context.Session(CsrfSessionKey)))
        If secretBytes Is Nothing Then Return False
        Dim supplied As String = Convert.ToString(suppliedToken)
        If supplied Is Nothing OrElse supplied.Length <> MaskedTokenLength Then Return False
        For Each c As Char In supplied
            If Not ((c >= "A"c AndAlso c <= "Z"c) OrElse (c >= "a"c AndAlso c <= "z"c) OrElse (c >= "0"c AndAlso c <= "9"c) OrElse c = "-"c OrElse c = "_"c) Then Return False
        Next
        Dim decoded As Byte()
        Try
            decoded = Convert.FromBase64String(supplied.Replace("-"c, "+"c).Replace("_"c, "/"c) & "==")
        Catch
            Return False
        End Try
        If decoded.Length <> 64 Then Return False
        Dim difference As Integer = 0
        For index As Integer = 0 To 31
            difference = difference Or ((decoded(index) Xor decoded(32 + index)) Xor secretBytes(index))
        Next
        Return difference = 0
    End Function

    Public Shared Sub BeginExecution(ByVal context As HttpContext, ByVal articleId As Integer, ByVal tcId As Integer)
        If context Is Nothing Then Return
        context.Items(ExecutionContextKey) = New CatalogAsyncCartExecutionResult With {
            .ArticleId = articleId,
            .TCId = NormalizeTCId(tcId)
        }
    End Sub

    Public Shared Function IsExecutionActive(ByVal context As HttpContext) As Boolean
        Return context IsNot Nothing AndAlso TypeOf context.Items(ExecutionContextKey) Is CatalogAsyncCartExecutionResult
    End Function

    Public Shared Sub CompleteExecution(ByVal context As HttpContext,
                                        ByVal success As Boolean,
                                        ByVal articleId As Integer,
                                        ByVal tcId As Integer,
                                        ByVal productName As String)
        If context Is Nothing Then Return

        Dim result As CatalogAsyncCartExecutionResult = TryCast(context.Items(ExecutionContextKey), CatalogAsyncCartExecutionResult)
        If result Is Nothing Then Return

        result.IsComplete = True
        result.Success = success
        result.ArticleId = articleId
        result.TCId = NormalizeTCId(tcId)
        result.ProductName = Convert.ToString(productName).Trim()
    End Sub

    Public Shared Function GetExecutionResult(ByVal context As HttpContext) As CatalogAsyncCartExecutionResult
        If context Is Nothing Then Return Nothing
        Return TryCast(context.Items(ExecutionContextKey), CatalogAsyncCartExecutionResult)
    End Function

    Public Shared Sub EndExecution(ByVal context As HttpContext)
        If context IsNot Nothing Then context.Items.Remove(ExecutionContextKey)
    End Sub

    Public Shared Function NormalizeTCId(ByVal tcId As Integer) As Integer
        Return If(tcId > 0, tcId, -1)
    End Function

End Class
