Option Strict On
Option Explicit On

Imports System

Module StorefrontSeoPolicyHarness
    Private _tests As Integer
    Private _failures As Integer

    Private Sub AssertEqual(ByVal name As String, ByVal expected As Object, ByVal actual As Object)
        _tests += 1
        If Not Object.Equals(expected, actual) Then
            _failures += 1
            Console.Error.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Sub AssertTrue(ByVal name As String, ByVal value As Boolean)
        AssertEqual(name, True, value)
    End Sub

    Private Sub AssertFalse(ByVal name As String, ByVal value As Boolean)
        AssertEqual(name, False, value)
    End Sub

    Private Function CountOccurrences(ByVal text As String, ByVal token As String) As Integer
        Dim count As Integer = 0
        Dim index As Integer = text.IndexOf(token, StringComparison.Ordinal)
        While index >= 0
            count += 1
            index = text.IndexOf(token, index + token.Length, StringComparison.Ordinal)
        End While
        Return count
    End Function

    ' Minimal RFC 9309 evaluator for the "*" group: longest matching rule wins, Allow wins a tie,
    ' "*" matches any sequence and a trailing "$" anchors the end. Matching is case-sensitive.
    Private Function IsRobotsAllowed(ByVal robotsText As String, ByVal pathAndQuery As String) As Boolean
        Dim bestLength As Integer = -1
        Dim bestAllow As Boolean = True
        Dim inStarGroup As Boolean = False
        For Each rawLine As String In robotsText.Split(New Char() {ControlChars.Cr, ControlChars.Lf}, StringSplitOptions.RemoveEmptyEntries)
            Dim line As String = rawLine.Trim()
            If line.StartsWith("#", StringComparison.Ordinal) Then Continue For
            Dim colon As Integer = line.IndexOf(":"c)
            If colon <= 0 Then Continue For
            Dim field As String = line.Substring(0, colon).Trim().ToLowerInvariant()
            Dim value As String = line.Substring(colon + 1).Trim()
            If field = "user-agent" Then
                inStarGroup = (value = "*")
                Continue For
            End If
            If Not inStarGroup OrElse String.IsNullOrEmpty(value) Then Continue For
            If field <> "allow" AndAlso field <> "disallow" Then Continue For
            If RobotsPatternMatches(value, pathAndQuery) Then
                Dim isAllow As Boolean = (field = "allow")
                If value.Length > bestLength OrElse (value.Length = bestLength AndAlso isAllow) Then
                    bestLength = value.Length
                    bestAllow = isAllow
                End If
            End If
        Next
        Return bestAllow
    End Function

    ' Naive parser that applies the first matching rule: a leading "Allow: /" would open everything.
    Private Function IsRobotsAllowedFirstMatch(ByVal robotsText As String, ByVal pathAndQuery As String) As Boolean
        Dim inStarGroup As Boolean = False
        For Each rawLine As String In robotsText.Split(New Char() {ControlChars.Cr, ControlChars.Lf}, StringSplitOptions.RemoveEmptyEntries)
            Dim line As String = rawLine.Trim()
            Dim colon As Integer = line.IndexOf(":"c)
            If line.StartsWith("#", StringComparison.Ordinal) OrElse colon <= 0 Then Continue For
            Dim field As String = line.Substring(0, colon).Trim().ToLowerInvariant()
            Dim value As String = line.Substring(colon + 1).Trim()
            If field = "user-agent" Then
                inStarGroup = (value = "*")
                Continue For
            End If
            If inStarGroup AndAlso (field = "allow" OrElse field = "disallow") AndAlso value <> "" AndAlso RobotsPatternMatches(value, pathAndQuery) Then
                Return field = "allow"
            End If
        Next
        Return True
    End Function

    Private Function RobotsPatternMatches(ByVal pattern As String, ByVal target As String) As Boolean
        Dim anchored As Boolean = pattern.EndsWith("$", StringComparison.Ordinal)
        If anchored Then pattern = pattern.Substring(0, pattern.Length - 1)
        Dim regexText As String = "^" & System.Text.RegularExpressions.Regex.Escape(pattern).Replace("\*", ".*") & If(anchored, "$", "")
        Return System.Text.RegularExpressions.Regex.IsMatch(target, regexText)
    End Function

    Sub Main()
        Dim tenantA As StorefrontSeoTenantIdentity = StorefrontCanonicalHostPolicy.CreateTenant(
            101, "Synthetic Alpha", "Alpha catalog", "shop-alpha.example", "www.shop-alpha.example", "alpha.svg", 1)
        Dim tenantB As StorefrontSeoTenantIdentity = StorefrontCanonicalHostPolicy.CreateTenant(
            202, "Synthetic Beta", "Beta catalog", "https://store-beta.example/path", "", "beta.svg", 2)

        AssertTrue("tenant A created", tenantA IsNot Nothing)
        AssertTrue("tenant B created", tenantB IsNot Nothing)
        AssertEqual("tenant A canonical base", "https://shop-alpha.example", tenantA.CanonicalBaseUrl)
        AssertEqual("tenant B canonical base", "https://store-beta.example", tenantB.CanonicalBaseUrl)
        AssertEqual("tenant A product canonical", "https://shop-alpha.example/articolo.aspx?id=42", StorefrontCanonicalHostPolicy.BuildCanonicalUrl(tenantA, "/articolo.aspx?id=42#details"))
        AssertEqual("tenant B product canonical", "https://store-beta.example/articolo.aspx?id=42", StorefrontCanonicalHostPolicy.BuildCanonicalUrl(tenantB, "/articolo.aspx?id=42"))
        AssertEqual("absolute canonical input rejected", "", StorefrontCanonicalHostPolicy.BuildCanonicalUrl(tenantA, "https://attacker.example/product"))
        AssertEqual("scheme-relative canonical input rejected", "", StorefrontCanonicalHostPolicy.BuildCanonicalUrl(tenantA, "//attacker.example/product"))

        AssertTrue("primary host accepted", StorefrontCanonicalHostPolicy.IsRequestHostAllowed(tenantA, "SHOP-ALPHA.EXAMPLE.", False))
        AssertTrue("configured alias accepted", StorefrontCanonicalHostPolicy.IsRequestHostAllowed(tenantA, "www.shop-alpha.example", False))
        AssertFalse("local flag does not bypass exact host", StorefrontCanonicalHostPolicy.IsRequestHostAllowed(tenantA, "localhost", True))
        AssertFalse("unknown host rejected", StorefrontCanonicalHostPolicy.IsRequestHostAllowed(tenantA, "altered.example", False))
        AssertFalse("cross-tenant host rejected", StorefrontCanonicalHostPolicy.IsRequestHostAllowed(tenantA, tenantB.CanonicalHost, False))

        Dim aliasRequest As New Uri("http://www.shop-alpha.example/articoli.aspx?q=desk")
        AssertEqual("alias redirected to canonical HTTPS", "https://shop-alpha.example/articoli.aspx?q=desk", StorefrontCanonicalHostPolicy.BuildCanonicalRedirect(aliasRequest, False, tenantA))
        AssertEqual("unknown host never redirected", "", StorefrontCanonicalHostPolicy.BuildCanonicalRedirect(New Uri("https://altered.example/articoli.aspx"), False, tenantA))
        AssertEqual("canonical HTTPS no redirect", "", StorefrontCanonicalHostPolicy.BuildCanonicalRedirect(New Uri("https://shop-alpha.example/articoli.aspx"), False, tenantA))

        Dim robotsA As String = StorefrontCanonicalHostPolicy.BuildRobotsText(tenantA)
        Dim robotsB As String = StorefrontCanonicalHostPolicy.BuildRobotsText(tenantB)
        AssertTrue("tenant A robots sitemap", robotsA.Contains("Sitemap: https://shop-alpha.example/sitemap.xml"))
        AssertTrue("tenant B robots sitemap", robotsB.Contains("Sitemap: https://store-beta.example/sitemap.xml"))
        AssertFalse("tenant A robots isolated from B", robotsA.Contains(tenantB.CanonicalHost))
        AssertFalse("tenant B robots isolated from A", robotsB.Contains(tenantA.CanonicalHost))

        ' SITE-CRAWL-ROBOTS-1A: robots that honour robots.txt must not crawl catalog URLs with a
        ' multi-value filter (ids joined by "|", written %7c by ThemeManager.CatalogFilterUrlById),
        ' which articoli.aspx already marks NOINDEX; every other catalog URL stays crawlable.
        For Each robotsText As String In New String() {robotsA, robotsB}
            For Each blockedUrl As String In New String() {
                "/articoli.aspx?mr=10%7c20",
                "/articoli.aspx?mr=10%7C20",
                "/articoli.aspx?mr=10|20",
                "/articoli.aspx?mr=10%7c20&sg=3&tp=4",
                "/articoli.aspx?st=1&ct=2&tp=3%7c4&pg=2",
                "/articoli.aspx?inpromo=1&mr=5%7c6&sg=1&tp=2",
                "/Articoli.aspx?st=1&ct=2&tp=3%7c4",
                "/articoli.aspx/x?mr=10%7c20",
                "/articoli.aspx?st=1&ct=2&mr=10|"}
                AssertFalse("robots blocks multi-value filter " & blockedUrl, IsRobotsAllowed(robotsText, blockedUrl))
            Next
            For Each allowedUrl As String In New String() {
                "/",
                "/articoli.aspx",
                "/articoli.aspx?st=1&ct=2",
                "/articoli.aspx?st=1&ct=2&tp=3&mr=9",
                "/articoli.aspx?st=1&ct=2&tp=3&gr=4&sg=5",
                "/articoli.aspx?st=1&ct=2&pg=3",
                "/articoli.aspx?q=trapano",
                "/articoli.aspx?inpromo=1",
                "/articoli.aspx?mr=10&mr=20",
                "/articoli.aspx?mr=10,20",
                "/Articoli.aspx?st=1&ct=2",
                "/articolo.aspx?id=5",
                "/robots.txt",
                "/sitemap.xml"}
                AssertTrue("robots allows " & allowedUrl, IsRobotsAllowed(robotsText, allowedUrl))
            Next
            AssertFalse("robots still blocks cart", IsRobotsAllowed(robotsText, "/carrello.aspx"))
            AssertFalse("robots still blocks rimuovi", IsRobotsAllowed(robotsText, "/articoli.aspx?st=1&rimuovi=mr"))
            AssertFalse("robots first-match parser still blocks filters", IsRobotsAllowedFirstMatch(robotsText, "/articoli.aspx?mr=10%7c20"))
            AssertFalse("robots first-match parser still blocks cart", IsRobotsAllowedFirstMatch(robotsText, "/carrello.aspx"))
            AssertFalse("robots has no crawl-delay", robotsText.IndexOf("Crawl-delay", StringComparison.OrdinalIgnoreCase) >= 0)
            AssertEqual("robots has a single user-agent group", 1, CountOccurrences(robotsText, "User-agent:"))
        Next

        Dim sitemapPaths As String() = {"/", "/articoli.aspx", "/articolo.aspx?id=42"}
        For Each sitemapPath As String In sitemapPaths
            Dim tenantAUrl As String = StorefrontCanonicalHostPolicy.BuildCanonicalUrl(tenantA, sitemapPath)
            Dim tenantBUrl As String = StorefrontCanonicalHostPolicy.BuildCanonicalUrl(tenantB, sitemapPath)
            AssertTrue("tenant A sitemap authority " & sitemapPath, tenantAUrl.StartsWith(tenantA.CanonicalBaseUrl & "/", StringComparison.Ordinal))
            AssertTrue("tenant B sitemap authority " & sitemapPath, tenantBUrl.StartsWith(tenantB.CanonicalBaseUrl & "/", StringComparison.Ordinal))
            AssertFalse("tenant A sitemap excludes B " & sitemapPath, tenantAUrl.Contains(tenantB.CanonicalHost))
            AssertFalse("tenant B sitemap excludes A " & sitemapPath, tenantBUrl.Contains(tenantA.CanonicalHost))
        Next

        AssertTrue("cart noindex", StorefrontCanonicalHostPolicy.IsNoIndexPath("/carrello.aspx"))
        AssertTrue("account noindex", StorefrontCanonicalHostPolicy.IsNoIndexPath("/my-account-orders.aspx?page=2"))
        AssertTrue("checkout noindex", StorefrontCanonicalHostPolicy.IsNoIndexPath("/ordine.aspx?ReturnUrl=x"))
        AssertTrue("legacy promotions noindex", StorefrontCanonicalHostPolicy.IsNoIndexPath("/promozioni.aspx"))
        For Each privateName As String In New String() {"track-your-order.aspx", "resetpassword.aspx", "registrazioneok.aspx", "Setup_Listino_Personalizzato.aspx", "bancasella.aspx", "responseClient.aspx"}
            AssertTrue("private page noindex " & privateName, StorefrontCanonicalHostPolicy.IsNoIndexPath("/" & privateName))
            AssertTrue("private page noindex with query " & privateName, StorefrontCanonicalHostPolicy.IsNoIndexPath("/" & privateName.ToUpperInvariant() & "?a=/x.aspx"))
        Next
        AssertTrue("private page under folder", StorefrontCanonicalHostPolicy.IsNoIndexPath("/BancaSella/responseClient.aspx"))
        AssertFalse("home indexable", StorefrontCanonicalHostPolicy.IsNoIndexPath("/Default.aspx"))
        AssertFalse("privacy indexable", StorefrontCanonicalHostPolicy.IsNoIndexPath("/privacy.aspx"))
        AssertFalse("query with private name stays indexable", StorefrontCanonicalHostPolicy.IsNoIndexPath("/articoli.aspx?r=/track-your-order.aspx"))
        AssertFalse("catalog indexable", StorefrontCanonicalHostPolicy.IsNoIndexPath("/articoli.aspx"))
        AssertFalse("product indexable", StorefrontCanonicalHostPolicy.IsNoIndexPath("/articolo.aspx"))

        AssertEqual("localhost configuration rejected", "", StorefrontCanonicalHostPolicy.NormalizeConfiguredBaseUrl("https://localhost:8443"))
        AssertEqual("credentialed URL rejected", "", StorefrontCanonicalHostPolicy.NormalizeConfiguredBaseUrl("https://user:pass@shop-alpha.example"))

        Console.WriteLine("SEO_POLICY_TESTS=" & _tests.ToString())
        Console.WriteLine("SEO_POLICY_FAILURES=" & _failures.ToString())
        If _failures > 0 Then Environment.ExitCode = 1
    End Sub
End Module
