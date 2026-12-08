param([string]$Root = (Split-Path -Parent $PSScriptRoot))

# PROMO-OFFER-BY-LISTINO-1A (decisione PO 2026-12-08): un'offerta vale per il listino su ogni sito dello stesso database,
# come il sito vecchio (vista vsuperarticoli). Nessun filtro sull'azienda che ha creato l'offerta (offerte.AziendeId,
# vOfferteDettagli.AziendeId); restano listino, date, abilitazione, NoPromo, cliente riservato (UtentiId) e campagna.
# Solo ASCII: Windows PowerShell 5.1.

$ErrorActionPreference = 'Stop'
$failures = 0
function Assert-True([bool]$Condition, [string]$Message) {
    if ($Condition) { Write-Host ('PASS ' + $Message) } else { Write-Host ('FAIL ' + $Message); $script:failures++ }
}

$resolver = [IO.File]::ReadAllText((Join-Path $Root 'App_Code\ProductPromotionEligibilityResolver.vb'))
$provider = [IO.File]::ReadAllText((Join-Path $Root 'App_Code\StorefrontPromotionCatalogProvider.vb'))
$ci = [Text.RegularExpressions.RegexOptions]::IgnoreCase

# 1. Nessuna condizione sull'azienda dell'offerta.
Assert-True (-not [regex]::IsMatch($resolver, '\bo\.AziendeId\s*=', $ci)) 'resolver: no filter on offerte.AziendeId'
Assert-True (-not [regex]::IsMatch($provider, '\boffer_header\.AziendeId\s*=', $ci)) 'catalog provider: no filter on offerte.AziendeId'
Assert-True (-not [regex]::IsMatch($provider, '\blegacy_detail\.AziendeId\s*=', $ci)) 'catalog provider: no filter on vOfferteDettagli.AziendeId'
Assert-True (-not [regex]::IsMatch($resolver + $provider, '\bAziendeId\s*=\s*[@?]', $ci)) 'no AziendeId parameter comparison left in offer SQL'

# 2. Le altre regole restano (resolver).
foreach ($clause in @('o.DaListino<=@listino', 'o.AListino>=@listino', 'al.NListino=@listino', 'o.UtentiId=@currentUserId',
                      'COALESCE(o.Abilitato,0)=1', 'COALESCE(a.NoPromo,0)=0', 'o.DataInizio<=@evaluationDate', 'o.DataFine>=@evaluationDate',
                      'o.id=@campaignId')) {
    Assert-True ($resolver.Contains($clause)) ('resolver keeps ' + $clause)
}
# 3. Le altre regole restano (catalogo: prezzo quantita 1 e filtro offerte).
foreach ($clause in @('offer_header.DaListino<=?', 'offer_header.AListino>=?', 'catalog.NListino=?', 'offer_header.UtentiId=?',
                      'COALESCE(offer_header.Abilitato,0)=1', 'COALESCE(article.NoPromo,0)=0', 'offer_header.DataInizio<=?', 'offer_header.DataFine>=?', 'offer_header.id=?')) {
    $count = ([regex]::Matches($provider, [regex]::Escape($clause))).Count
    Assert-True ($count -ge 2) ('catalog provider keeps ' + $clause + ' in both queries (found ' + $count + ')')
}
# 4. Il contesto azienda resta obbligatorio (fail-closed) nel resolver.
Assert-True ([regex]::IsMatch($resolver, 'CompanyId\s*<=\s*0')) 'resolver still requires a resolved company (fail-closed)'

if ($failures -gt 0) { Write-Host ('RESULT FAIL ' + $failures); exit 1 }
Write-Host 'RESULT PASS'
exit 0
