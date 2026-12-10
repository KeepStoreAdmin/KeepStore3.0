Imports System
Imports System.Configuration
Imports System.IO
Imports System.Security.Cryptography
Imports System.Web.Configuration
Imports System.Xml
Imports MySql.Data.MySqlClient

' Tool-only reader. Never log the returned value or propagate configuration exceptions.
Public NotInheritable Class KeepStoreConfigurationReader
    Private Sub New()
    End Sub

    Public Shared Function ValidateConfigurationPath(ByVal configurationPath As String) As String
        Try
            If String.IsNullOrWhiteSpace(configurationPath) OrElse Not Path.IsPathRooted(configurationPath) Then Throw New ArgumentException()
            Dim fullPath As String = Path.GetFullPath(configurationPath)
            If Not File.Exists(fullPath) Then Throw New ArgumentException()
            Dim directory As New DirectoryInfo(Path.GetDirectoryName(fullPath))
            Do While directory IsNot Nothing
                If (directory.Attributes And FileAttributes.ReparsePoint) <> 0 Then Throw New ArgumentException()
                directory = directory.Parent
            Loop
            If (File.GetAttributes(fullPath) And FileAttributes.ReparsePoint) <> 0 Then Throw New ArgumentException()
            Return fullPath
        Catch
            Throw New ArgumentException("DBCFG_PATH_INVALID")
        End Try
    End Function

    Public Shared Function OpenConfiguration(ByVal configurationPath As String) As Configuration
        Try
            Dim target As String = ValidateConfigurationPath(configurationPath)
            Dim map As New WebConfigurationFileMap()
            map.VirtualDirectories.Add("/", New VirtualDirectoryMapping(Path.GetDirectoryName(target), True, Path.GetFileName(target)))
            Dim configuration As Configuration = WebConfigurationManager.OpenMappedWebConfiguration(map, "/")
            If Not String.Equals(Path.GetFullPath(configuration.FilePath), target, StringComparison.OrdinalIgnoreCase) Then Throw New ArgumentException()
            Return configuration
        Catch
            Throw New ArgumentException("DBCFG_CONFIGURATION_INVALID")
        End Try
    End Function

    Public Shared Function ReadConnectionString(ByVal applicationRoot As String, Optional ByVal connectionName As String = "EntropicConnectionString") As String
        Try
            If String.IsNullOrWhiteSpace(applicationRoot) OrElse Not Path.IsPathRooted(applicationRoot) Then Throw New ArgumentException()
            Return ReadConnectionStringFromFile(Path.Combine(applicationRoot, "web.config"), connectionName)
        Catch
            Throw New ArgumentException("DBCFG_CONNECTION_INVALID")
        End Try
    End Function

    Public Shared Function ReadConnectionStringFromFile(ByVal configurationPath As String, Optional ByVal connectionName As String = "EntropicConnectionString") As String
        Try
            If String.IsNullOrWhiteSpace(connectionName) OrElse connectionName <> connectionName.Trim() Then Throw New ArgumentException()
            Dim target As String = ValidateConfigurationPath(configurationPath)
            Dim configuration As Configuration = OpenConfiguration(target)
            Dim expectedOrigin As String = ValidateDeclaredSection(target, configuration)
            Dim external As Boolean = Not String.Equals(expectedOrigin, target, StringComparison.OrdinalIgnoreCase)
            Dim section As ConnectionStringsSection = TryCast(configuration.GetSection("connectionStrings"), ConnectionStringsSection)
            If section Is Nothing Then Throw New ArgumentException()
            If external Then
                If Not String.Equals(section.SectionInformation.ConfigSource, ExternalFileName, StringComparison.Ordinal) Then Throw New ArgumentException()
            ElseIf Not String.IsNullOrEmpty(section.SectionInformation.ConfigSource) Then
                Throw New ArgumentException()
            End If
            Dim selected As ConnectionStringSettings = Nothing
            For Each entry As ConnectionStringSettings In section.ConnectionStrings
                If String.Equals(entry.Name, connectionName, StringComparison.Ordinal) Then
                    If selected IsNot Nothing Then Throw New ArgumentException()
                    selected = entry
                End If
            Next
            If selected Is Nothing OrElse Not String.Equals(selected.ProviderName, "MySql.Data.MySqlClient", StringComparison.Ordinal) Then Throw New ArgumentException()
            Dim origin As String = selected.ElementInformation.Source
            If String.IsNullOrWhiteSpace(origin) OrElse Not String.Equals(Path.GetFullPath(origin), expectedOrigin, StringComparison.OrdinalIgnoreCase) Then Throw New ArgumentException()
            Dim value As String = selected.ConnectionString
            If String.IsNullOrWhiteSpace(value) Then Throw New ArgumentException()
            Dim builder As New MySqlConnectionStringBuilder(value)
            If Not builder.ShouldSerialize("server") OrElse Not builder.ShouldSerialize("database") OrElse String.IsNullOrWhiteSpace(builder.Server) OrElse String.IsNullOrWhiteSpace(builder.Database) Then Throw New ArgumentException()
            Return value
        Catch
            ' Do not retain InnerException: native errors can contain decrypted values/paths.
            Throw New ArgumentException("DBCFG_CONNECTION_INVALID")
        End Try
    End Function

    ' CONNECTIONSTRINGS-CONFIG-SOURCE-1A: the only external file accepted is this exact sibling of web.config, unencrypted.
    Public Const ExternalFileName As String = "connectionStrings.config"

    ' Returns the file the selected entry must come from: web.config itself, or the external sibling file.
    Private Shared Function ValidateDeclaredSection(ByVal target As String, ByVal configuration As Configuration) As String
        ' Inspect only section protection/source metadata. Values are resolved exclusively
        ' by .NET below. Preflight prevents the native RSA provider creating a missing key
        ' during a failed decrypt, and rejects any external section other than the exact
        ' plain sibling file before opening it.
        Dim providerName As String = Nothing
        Dim source As String = Nothing
        Dim declarations As Integer = 0
        Dim options As New XmlReaderSettings()
        options.DtdProcessing = DtdProcessing.Prohibit
        options.XmlResolver = Nothing
        Using reader As XmlReader = XmlReader.Create(target, options)
            While reader.Read()
                If reader.NodeType = XmlNodeType.Element AndAlso reader.Depth = 1 AndAlso reader.LocalName = "connectionStrings" Then
                    declarations += 1
                    source = reader.GetAttribute("configSource")
                    providerName = reader.GetAttribute("configProtectionProvider")
                    If source IsNot Nothing AndAlso reader.AttributeCount <> 1 Then Throw New ArgumentException()
                End If
            End While
        End Using
        If declarations <> 1 Then Throw New ArgumentException()
        If source IsNot Nothing Then Return ValidateExternalFile(target, source)
        If String.IsNullOrEmpty(providerName) Then Return target
        Dim providers As ProtectedConfigurationSection = TryCast(configuration.GetSection("configProtectedData"), ProtectedConfigurationSection)
        If providers Is Nothing Then Throw New ArgumentException()
        Dim settings As ProviderSettings = providers.Providers(providerName)
        If settings Is Nothing OrElse Not String.Equals(settings.ElementInformation.Source, target, StringComparison.OrdinalIgnoreCase) Then Throw New ArgumentException()
        If Type.GetType(settings.Type, False) IsNot GetType(RsaProtectedConfigurationProvider) Then Throw New ArgumentException()
        Dim machine As Boolean
        If Not Boolean.TryParse(settings.Parameters("useMachineContainer"), machine) Then Throw New ArgumentException()
        Dim container As String = settings.Parameters("keyContainerName")
        If String.IsNullOrWhiteSpace(container) Then Throw New ArgumentException()
        Dim parameters As New CspParameters()
        parameters.KeyContainerName = container
        parameters.Flags = CspProviderFlags.UseExistingKey
        If machine Then parameters.Flags = parameters.Flags Or CspProviderFlags.UseMachineKeyStore
        Using key As New RSACryptoServiceProvider(parameters)
            If key.PublicOnly Then Throw New ArgumentException()
        End Using
        Return target
    End Function

    Private Shared Function ValidateExternalFile(ByVal target As String, ByVal source As String) As String
        If Not String.Equals(source, ExternalFileName, StringComparison.Ordinal) Then Throw New ArgumentException()
        Dim folder As String = Path.GetDirectoryName(target)
        Dim external As String = ValidateConfigurationPath(Path.Combine(folder, source))
        If Not String.Equals(Path.GetDirectoryName(external), folder, StringComparison.OrdinalIgnoreCase) OrElse
           Not String.Equals(Path.GetFileName(external), ExternalFileName, StringComparison.OrdinalIgnoreCase) Then Throw New ArgumentException()
        Dim roots As Integer = 0
        Dim options As New XmlReaderSettings()
        options.DtdProcessing = DtdProcessing.Prohibit
        options.XmlResolver = Nothing
        Using reader As XmlReader = XmlReader.Create(external, options)
            While reader.Read()
                If reader.NodeType <> XmlNodeType.Element Then Continue While
                If reader.Depth = 0 Then
                    roots += 1
                    If reader.LocalName <> "connectionStrings" OrElse Not String.IsNullOrEmpty(reader.NamespaceURI) Then Throw New ArgumentException()
                    If reader.GetAttribute("configProtectionProvider") IsNot Nothing OrElse reader.GetAttribute("configSource") IsNot Nothing Then Throw New ArgumentException()
                ElseIf reader.LocalName = "EncryptedData" Then
                    Throw New ArgumentException()
                End If
            End While
        End Using
        If roots <> 1 Then Throw New ArgumentException()
        Return external
    End Function
End Class
