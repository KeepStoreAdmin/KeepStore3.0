[CmdletBinding()]
param([string]$Mutate = '')

# CART-FREE-SHIPPING-LIST-EXACT-1A. Spedizione gratis nel carrello: il listino si confronta come numero intero ("11;" non vale per il listino 1).
# Compila le funzioni VERE di App_Code/CartAuthoritativeReadModel.vb in una classe di prova. Nessun database. Solo ASCII.
# Mutazioni: -Mutate indexof | notrim | sign  (ognuna deve dare FAIL).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$text = [IO.File]::ReadAllText((Join-Path (Split-Path -Parent $PSScriptRoot) 'App_Code\CartAuthoritativeReadModel.vb')).Replace("`r`n", "`n")
function Get-Member([string]$name) {
    $m = [regex]::Match($text, '(?ms)^    (?:Public|Private)(?: Shared)? Function ' + $name + '\(.*?^    End Function$')
    if ($m.Success) { return $m.Value }
    return ''
}
$body = (@('GetStandardItems', 'GetFreeShippingItems', 'IsFreeShipping', 'ContainsExactListino', 'ReadColumn', 'TryReadDate') | ForEach-Object { Get-Member $_ }) -join "`n`n"
if ($Mutate) {
    $before = $body
    if ($Mutate -eq 'indexof') { $body = $body.Replace('If Not ContainsExactListino(configuredLists, _owner.Listino) Then Return False', 'If configuredLists.IndexOf(_owner.Listino.ToString() & ";", StringComparison.Ordinal) < 0 Then Return False') }
    if ($Mutate -eq 'notrim') { $body = $body.Replace('token.Trim()', 'token') }
    if ($Mutate -eq 'sign') { $body = $body.Replace('NumberStyles.None', 'NumberStyles.AllowLeadingSign') }
    if ($body -eq $before) { throw 'MUTATION_NOT_APPLIED' }
}
$code = @"
Option Strict On
Option Explicit On
Imports System
Imports System.Data
Imports System.Globalization
Public Class OwnerStub
    Public Listino As Integer
End Class
Public Class CartFreeProbe
    Private ReadOnly _owner As New OwnerStub()
    Private ReadOnly _items As New DataTable()
    Public Shared Function Run(lists As Object, listino As Integer, startsOn As Object, endsOn As Object) As String
        Dim p As New CartFreeProbe()
        p._owner.Listino = listino
        p._items.Columns.Add("Id", GetType(Integer))
        p._items.Columns.Add("SpedizioneGratis_Listini", GetType(String))
        p._items.Columns.Add("SpedizioneGratis_Data_Inizio", GetType(Date))
        p._items.Columns.Add("SpedizioneGratis_Data_Fine", GetType(Date))
        p._items.Rows.Add(7, If(lists, DBNull.Value), If(startsOn, DBNull.Value), If(endsOn, DBNull.Value))
        Return p.GetFreeShippingItems().Rows.Count.ToString() & p.GetStandardItems().Rows.Count.ToString()
    End Function
$body
End Class
"@
Add-Type -TypeDefinition $code -Language VisualBasic -ReferencedAssemblies 'System.Data', 'System.Xml'
$oggi = [DateTime]::Today; $ieri = $oggi.AddDays(-1); $domani = $oggi.AddDays(1)
$fail = 0
$cases = @(
    @('11 non vale per 1', '11;', 1, $ieri, $domani, '01'), @('112 non vale per 12', '112;', 12, $ieri, $domani, '01'), @('21 non vale per 1', '2;21;', 1, $ieri, $domani, '01'),
    @('1 vale per 1', '1;', 1, $ieri, $domani, '10'), @('in mezzo', '1;2;11;', 2, $ieri, $domani, '10'), @('ultimo', '1;2;11;', 11, $ieri, $domani, '10'),
    @('senza separatore finale', '1;2', 2, $ieri, $domani, '10'), @('spazio', '1 ; 2;', 2, $ieri, $domani, '10'), @('spazio prima del separatore', "1`t;", 1, $ieri, $domani, '10'),
    @('segno', '+1;', 1, $ieri, $domani, '01'), @('pezzo non valido ignorato', 'x;;1;', 1, $ieri, $domani, '10'), @('vuoto', '', 1, $ieri, $domani, '01'), @('nullo', $null, 1, $ieri, $domani, '01'),
    @('listino zero', '0;', 0, $ieri, $domani, '01'), @('inizia oggi', '1;', 1, $oggi, $oggi, '10'), @('non iniziata', '1;', 1, $domani, $null, '01'), @('scaduta', '1;', 1, $ieri, $ieri, '01'),
    @('senza inizio', '1;', 1, $null, $domani, '01'), @('senza fine, come prima', '1;', 1, $ieri, $null, '10')
)
foreach ($c in $cases) {
    $got = [CartFreeProbe]::Run($c[1], $c[2], $c[3], $c[4])
    if ($got -eq $c[5]) { Write-Host ('OK   ' + $c[0]) } else { $fail++; Write-Host ('FAIL ' + $c[0] + ' atteso ' + $c[5] + ' avuto ' + $got) }
}
Write-Host ('CART_FREE_SHIPPING_LISTINO ' + $(if ($fail) { 'FAIL' } else { 'PASS' }) + ' checks=' + $cases.Count + ' failures=' + $fail)
if ($fail) { exit 1 }
