Option Strict On
Option Explicit On

' SITEMAP-INCOMPLETE-CACHE-1A: database finto e identita finta, compilati solo nell'applicazione di prova di Tools/Test-SitemapCache.ps1.
' Il comportamento si legge a ogni apertura da App_Data/modo.txt; ogni apertura aggiunge un carattere ad App_Data/aperture.txt.
Imports System
Imports System.Collections.Generic
Imports System.IO
Imports System.Web

Public NotInheritable Class StorefrontSeoTenantContext
    Public Shared Function Resolve(ByVal context As HttpContext) As StorefrontSeoTenantIdentity
        If SitemapFakeMode.Read() = "azienda" Then Return Nothing
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontCanonicalHostPolicy.CreateTenant(1, "Prova", "Prova", "https://shop-alpha.example", "", "", 3)
        Return tenant
    End Function
End Class

Public NotInheritable Class SitemapFakeMode
    Public Shared Function Folder() As String
        Return Path.Combine(HttpRuntime.AppDomainAppPath, "App_Data")
    End Function
    Public Shared Function Read() As String
        Return File.ReadAllText(Path.Combine(Folder(), "modo.txt")).Trim()
    End Function
End Class

Namespace Global.MySql.Data.MySqlClient
    Public Class MySqlConnection
        Implements IDisposable
        Public Sub New(ByVal connectionString As String)
        End Sub
        Public Sub Open()
            File.AppendAllText(Path.Combine(SitemapFakeMode.Folder(), "aperture.txt"), "x")
            If SitemapFakeMode.Read() = "giu" Then Throw New InvalidOperationException("guasto di prova")
        End Sub
        Public Sub Dispose() Implements IDisposable.Dispose
        End Sub
    End Class

    Public Class MySqlParameterCollection
        Public Sub AddWithValue(ByVal name As String, ByVal value As Object)
        End Sub
    End Class

    Public Class MySqlCommand
        Implements IDisposable
        Private ReadOnly _sql As String
        Public Property CommandType As Global.System.Data.CommandType
        Public Property CommandTimeout As Integer
        Public ReadOnly Parameters As New MySqlParameterCollection()
        Public Sub New(ByVal sql As String, ByVal connection As MySqlConnection)
            _sql = sql
        End Sub
        Public Function ExecuteReader() As MySqlDataReader
            Return New MySqlDataReader(_sql.Contains("CategorieId"), SitemapFakeMode.Read())
        End Function
        Public Sub Dispose() Implements IDisposable.Dispose
        End Sub
    End Class

    Public Class MySqlDataReader
        Implements IDisposable
        Private ReadOnly _catalog As Boolean
        Private ReadOnly _mode As String
        Private ReadOnly _count As Integer
        Private _row As Integer
        Public Sub New(ByVal catalog As Boolean, ByVal mode As String)
            _catalog = catalog
            _mode = mode
            _count = If(catalog, 4, 10)
            If mode = "tanti" AndAlso Not catalog Then _count = 45010
            If mode = "zero" OrElse (mode = "zeroprodotti" AndAlso Not catalog) Then _count = 0
        End Sub
        Public Function Read() As Boolean
            If _row = 3 AndAlso ((_mode = "prodotti" AndAlso Not _catalog) OrElse (_mode = "catalogo" AndAlso _catalog)) Then
                Throw New InvalidOperationException("guasto di prova a meta lettura")
            End If
            _row += 1
            Return _row <= _count
        End Function
        Default Public ReadOnly Property Item(ByVal name As String) As Object
            Get
                Return _row
            End Get
        End Property
        Public Function GetOrdinal(ByVal name As String) As Integer
            Return 0
        End Function
        Public Function IsDBNull(ByVal ordinal As Integer) As Boolean
            Return False
        End Function
        Public Function GetValue(ByVal ordinal As Integer) As Object
            Return _row
        End Function
        Public Sub Dispose() Implements IDisposable.Dispose
        End Sub
    End Class
End Namespace
