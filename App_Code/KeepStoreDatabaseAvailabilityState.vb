Option Strict On
Option Explicit On

Imports System
Imports System.Threading

' SITE-DB-DOWN-503-1A: stato «database raggiungibile o no», senza dipendenze (si prova in memoria con orologio e sonda finti).
' Una sola richiesta alla volta esegue la sonda; la sonda decide da sola (due tentativi), nessun'altra eccezione decide.
' Database giu: respinte tutte le richieste per DownTicks, poi UNA richiesta riprova e le altre restano respinte finche non ha finito.
Public NotInheritable Class KeepStoreDatabaseAvailabilityState
    Private ReadOnly _probeIntervalTicks As Long
    Private ReadOnly _downTicks As Long
    Private _nextProbeTicks As Long
    Private _downUntilTicks As Long
    Private _down As Integer
    Private _probing As Integer

    Public Sub New(ByVal probeInterval As TimeSpan, ByVal downFor As TimeSpan)
        _probeIntervalTicks = probeInterval.Ticks
        _downTicks = downFor.Ticks
    End Sub

    ' Anticipa la prossima sonda (un errore del database visto altrove). Non cambia lo stato.
    Public Sub RequestProbe()
        Interlocked.Exchange(_nextProbeTicks, 0L)
    End Sub

    ' Vero = database giu: la richiesta va respinta.
    Public Function IsDown(ByVal clock As Func(Of Long), ByVal probe As Func(Of Boolean)) As Boolean
        Dim now As Long = clock()
        Dim wasDown As Boolean = (Interlocked.CompareExchange(_down, 0, 0) = 1)
        If wasDown AndAlso now < Interlocked.Read(_downUntilTicks) Then Return True
        If Not wasDown AndAlso now < Interlocked.Read(_nextProbeTicks) Then Return False

        If Interlocked.CompareExchange(_probing, 1, 0) <> 0 Then Return wasDown
        Try
            Dim alive As Boolean = False
            Try
                alive = probe() OrElse probe()
            Catch
                alive = False
            End Try
            Dim after As Long = clock()
            If alive Then
                Interlocked.Exchange(_nextProbeTicks, after + _probeIntervalTicks)
                Interlocked.Exchange(_down, 0)
            Else
                Interlocked.Exchange(_downUntilTicks, after + _downTicks)
                Interlocked.Exchange(_down, 1)
            End If
            Return Not alive
        Finally
            Interlocked.Exchange(_probing, 0)
        End Try
    End Function
End Class
