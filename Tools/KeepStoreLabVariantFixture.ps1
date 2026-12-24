# TAGLIE-COLORI-SITO-1A - articoli di prova con varianti, clonati da uno vero (solo LAB). Marcatore: Codice LIKE 'KSTCS1A-%'.
# Una sola chiamata SQL per creare e una per togliere: il LAB e condiviso e ogni chiamata puo aspettare un'altra prova.
# Durante la prova le righe del carrello dell'utente PROVA stanno da parte (LoginId 2154000) e tornano alla fine.
$LAB = "@@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'"
$MARK = 'KSTCS1A-'
function Get-SqlValue($lines) {
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if (([string]$lines[$i]).Trim() -eq 'ksval') { return ([string]$lines[$i + 1]).Trim() } }
    foreach ($l in $lines) { $m = [regex]::Match([string]$l, '(?s)ksval\r?\n([^\r\n]*)'); if ($m.Success) { return $m.Groups[1].Value.Trim() } }
    return ''
}
function Remove-VariantFixture {
    $sql = @"
SET @ok = (SELECT IF($LAB,1,0));
CREATE TEMPORARY TABLE ks_ids AS SELECT id FROM articoli WHERE Codice LIKE '$MARK%' AND @ok=1;
DELETE FROM carrello WHERE ArticoliId IN (SELECT id FROM ks_ids);
UPDATE carrello SET LoginId=2154 WHERE LoginId=2154000 AND @ok=1;
DELETE FROM wishlist WHERE id_articolo IN (SELECT id FROM ks_ids);
DELETE FROM articoli_giacenze WHERE ArticoliId IN (SELECT id FROM ks_ids);
DELETE FROM articoli_listini WHERE ArticoliId IN (SELECT id FROM ks_ids);
DELETE FROM articoli_tagliecolori WHERE ArticoliId IN (SELECT id FROM ks_ids) OR (Barcode LIKE 'KSTCS1A%' AND @ok=1);
DELETE FROM articoli WHERE Codice LIKE '$MARK%' AND @ok=1;
UPDATE aziende SET TC=0 WHERE id=1 AND @ok=1;
SELECT CONCAT((SELECT COUNT(*) FROM articoli WHERE Codice LIKE '$MARK%'),'|',(SELECT COUNT(*) FROM articoli_tagliecolori),'|',(SELECT COUNT(*) FROM articoli_giacenze WHERE TCid>0),'|',(SELECT TC FROM aziende WHERE id=1),'|',(SELECT COUNT(*) FROM carrello WHERE LoginId=2154000)) AS ksval;
"@
    return ((Get-SqlValue (Invoke-Sql $sql -Write)) -eq '0|0|0|0|0')
}
function New-VariantFixture([int]$baseId = 20063) {
    # lettera -> varianti (taglia, colore, giacenza); taglia -1 = riga senza variante
    $def = [ordered]@{ A = @(@(4,5,0),@(3,5,5),@(4,6,3)); B = @(@(4,5,4),@(3,5,2),@(-1,0,6)); C = @(,@(-1,0,5)); D = @(,@(4,5,4)); E = @(@(4,5,0),@(3,5,0)) }
    $sql = "SET @ok = (SELECT IF($LAB,1,0)); SET SESSION group_concat_max_len=100000;`n"
    $sql += "UPDATE carrello SET LoginId=2154000 WHERE LoginId=2154 AND @ok=1;`n"
    $sql += "SELECT GROUP_CONCAT(CONCAT('``',COLUMN_NAME,'``') ORDER BY ORDINAL_POSITION) INTO @c FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='articoli' AND COLUMN_NAME NOT IN ('id','Codice','Ean','Descrizione1');`n"
    $sql += "SELECT GROUP_CONCAT(CONCAT('``',COLUMN_NAME,'``') ORDER BY ORDINAL_POSITION) INTO @l FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='articoli_listini' AND COLUMN_NAME NOT IN ('id','ArticoliId');`n"
    $sql += "SET @s=CONCAT('INSERT INTO articoli (Codice,Ean,Descrizione1,',@c,') SELECT ?,?,?,',@c,' FROM articoli WHERE id=$baseId AND @ok=1'); PREPARE ks_a FROM @s;`n"
    $sql += "SET @s=CONCAT('INSERT INTO articoli_listini (ArticoliId,',@l,') SELECT @a,',@l,' FROM articoli_listini WHERE ArticoliId=$baseId AND @ok=1'); PREPARE ks_l FROM @s;`n"
    foreach ($k in $def.Keys) {
        $sql += "SET @p1='$MARK$k',@p2='990000000000$([int][char]$k)',@p3='Maglia provataglie $k'; EXECUTE ks_a USING @p1,@p2,@p3; SET @a=LAST_INSERT_ID(); EXECUTE ks_l;`n"
        $n = 0
        foreach ($v in $def[$k]) {
            $n++
            if ($v[0] -eq -1) { $sql += "SET @v=-1;`n" }
            else { $sql += "INSERT INTO articoli_tagliecolori (ArticoliId,TagliaId,ColoreId,Barcode) VALUES (@a,$($v[0]),$($v[1]),'KSTCS1A$k$n'); SET @v=LAST_INSERT_ID();`n" }
            $sql += "INSERT INTO articoli_giacenze (MagazziniId,ArticoliId,Giacenza,InOrdine,Disponibilita,Impegnata,ScortaMinima,TCid) VALUES (1,@a,$($v[2]),0,$($v[2]),0,0,@v);`n"
        }
    }
    $sql += "INSERT INTO wishlist (id_utente,id_articolo) SELECT 5630,id FROM articoli WHERE Codice IN ('${MARK}A','${MARK}B','${MARK}C','${MARK}E') AND @ok=1;`n"
    $sql += "UPDATE aziende SET TC=1 WHERE id=1 AND @ok=1;`n"
    $sql += "SELECT CONCAT((SELECT GROUP_CONCAT(CONCAT(RIGHT(Codice,1),'=',id)) FROM articoli WHERE Codice LIKE '$MARK%'),',',(SELECT GROUP_CONCAT(CONCAT(SUBSTRING(Barcode,8),'=',id)) FROM articoli_tagliecolori WHERE Barcode LIKE 'KSTCS1A%')) AS ksval;`n"
    $map = @{}
    foreach ($r in (Get-SqlValue (Invoke-Sql $sql -Write)).Split(',')) { $p = $r.Split('='); if ($p.Count -eq 2) { $map[$p[0]] = [int]$p[1] } }
    if ($map.Count -ne 13) { throw ('FIXTURE_NOT_CREATED ' + $map.Count) }
    return $map
}
