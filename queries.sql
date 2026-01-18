-- ============================================
-- VOORBEELD QUERIES - PERIODE SELECTIES
-- ============================================

USE timeline_db;

-- ============================================
-- SELECTIE PER JAAR
-- ============================================

-- Alle visits in 2021
SELECT * FROM visits WHERE year = 2021;

-- Samenvatting per jaar
SELECT 
    year,
    COUNT(*) as aantal_visits,
    COUNT(DISTINCT date) as actieve_dagen,
    SUM(duration_minutes) as totaal_minuten,
    ROUND(SUM(duration_minutes) / 60, 1) as totaal_uren
FROM visits
GROUP BY year
ORDER BY year;

-- Totale afstand per jaar
SELECT 
    year,
    COUNT(*) as aantal_verplaatsingen,
    ROUND(SUM(distance_meters) / 1000, 1) as totaal_km
FROM activities
GROUP BY year
ORDER BY year;

-- ============================================
-- SELECTIE PER MAAND
-- ============================================

-- Alle visits in maart 2021
SELECT * FROM visits WHERE year = 2021 AND month = 3;

-- Samenvatting per maand voor een jaar
SELECT 
    year,
    month,
    COUNT(*) as aantal_visits,
    COUNT(DISTINCT date) as actieve_dagen,
    ROUND(SUM(duration_minutes) / 60, 1) as totaal_uren
FROM visits
WHERE year = 2021
GROUP BY year, month
ORDER BY month;

-- Top locaties per maand
SELECT 
    v.year, 
    v.month,
    COALESCE(l.name, l.place_id) as locatie,
    l.semantic_type,
    COUNT(*) as bezoeken,
    SUM(v.duration_minutes) as totaal_minuten
FROM visits v
LEFT JOIN locations l ON v.location_id = l.id
WHERE v.year = 2021 AND v.month = 7
GROUP BY v.year, v.month, v.location_id, l.name, l.place_id, l.semantic_type
ORDER BY bezoeken DESC
LIMIT 10;

-- ============================================
-- SELECTIE PER WEEK
-- ============================================

-- Alle visits in week 25 van 2021
SELECT * FROM visits WHERE year = 2021 AND week = 25;

-- Weekoverzicht
SELECT 
    year,
    week,
    MIN(date) as week_start,
    MAX(date) as week_end,
    COUNT(*) as aantal_visits,
    COUNT(DISTINCT date) as actieve_dagen
FROM visits
WHERE year = 2021
GROUP BY year, week
ORDER BY week;

-- ============================================
-- SELECTIE PER DAG
-- ============================================

-- Alle activiteit op een specifieke dag
SELECT 
    'visit' as type,
    start_time,
    end_time,
    duration_minutes,
    v.semantic_type,
    COALESCE(l.name, l.place_id) as locatie
FROM visits v
LEFT JOIN locations l ON v.location_id = l.id
WHERE v.date = '2021-07-15'

UNION ALL

SELECT 
    'activity' as type,
    start_time,
    end_time,
    duration_minutes,
    activity_type as semantic_type,
    CONCAT(ROUND(distance_meters/1000, 2), ' km') as locatie
FROM activities
WHERE date = '2021-07-15'

ORDER BY start_time;

-- Dagelijkse tijdlijn
SELECT 
    DATE_FORMAT(start_time, '%H:%i') as tijd,
    'BEZOEK' as type,
    COALESCE(l.name, v.semantic_type, 'Onbekend') as omschrijving,
    duration_minutes as duur_min
FROM visits v
LEFT JOIN locations l ON v.location_id = l.id
WHERE v.date = '2021-07-15'

UNION ALL

SELECT 
    DATE_FORMAT(start_time, '%H:%i') as tijd,
    activity_type as type,
    CONCAT(ROUND(distance_meters/1000, 2), ' km') as omschrijving,
    duration_minutes as duur_min
FROM activities
WHERE date = '2021-07-15'

ORDER BY tijd;

-- ============================================
-- SELECTIE PER WEEKDAG
-- ============================================

-- Gemiddeld gedrag per weekdag (1=zondag, 2=maandag, etc.)
SELECT 
    day_of_week,
    CASE day_of_week
        WHEN 1 THEN 'Zondag'
        WHEN 2 THEN 'Maandag'
        WHEN 3 THEN 'Dinsdag'
        WHEN 4 THEN 'Woensdag'
        WHEN 5 THEN 'Donderdag'
        WHEN 6 THEN 'Vrijdag'
        WHEN 7 THEN 'Zaterdag'
    END as dag_naam,
    COUNT(*) as totaal_visits,
    ROUND(AVG(duration_minutes), 0) as gem_duur_min
FROM visits
GROUP BY day_of_week
ORDER BY day_of_week;

-- ============================================
-- DATUM BEREIK SELECTIES
-- ============================================

-- Selectie op datum bereik
SELECT * FROM visits 
WHERE start_time BETWEEN '2021-07-01' AND '2021-07-31';

-- Zomervakantie periode
SELECT * FROM visits 
WHERE date BETWEEN '2021-07-15' AND '2021-08-15';

-- ============================================
-- EVENT TAGS BEHEER
-- ============================================

-- Nieuwe event tag aanmaken
INSERT INTO event_tags (name, description, start_date, end_date, color) VALUES
('2021 Vakantie Zweden', 'Zomervakantie met camper door Zweden', '2021-07-10', '2021-07-28', '#4CAF50'),
('2019 Voorjaar Motor rit', 'Motorrit door de Ardennen', '2019-04-20', '2019-04-22', '#FF9800'),
('2022 Kerst Familie', 'Kerstdagen bij familie', '2022-12-24', '2022-12-26', '#E91E63'),
('2020 Lockdown', 'Corona lockdown periode', '2020-03-15', '2020-06-01', '#9E9E9E');

-- Visits koppelen aan een tag (op basis van datum)
INSERT INTO visit_tags (visit_id, tag_id)
SELECT v.id, t.id
FROM visits v
CROSS JOIN event_tags t
WHERE t.name = '2021 Vakantie Zweden'
  AND v.date BETWEEN t.start_date AND t.end_date;

-- Activities koppelen aan een tag
INSERT INTO activity_tags (activity_id, tag_id)
SELECT a.id, t.id
FROM activities a
CROSS JOIN event_tags t
WHERE t.name = '2021 Vakantie Zweden'
  AND a.date BETWEEN t.start_date AND t.end_date;

-- Alle visits voor een specifieke tag
SELECT 
    v.*,
    COALESCE(l.name, l.place_id) as locatie,
    t.name as event_naam
FROM visits v
JOIN visit_tags vt ON v.id = vt.visit_id
JOIN event_tags t ON vt.tag_id = t.id
LEFT JOIN locations l ON v.location_id = l.id
WHERE t.name = '2021 Vakantie Zweden'
ORDER BY v.start_time;

-- Samenvatting per event tag
SELECT 
    t.name,
    t.start_date,
    t.end_date,
    COUNT(DISTINCT vt.visit_id) as aantal_visits,
    COUNT(DISTINCT at.activity_id) as aantal_activities,
    (SELECT SUM(distance_meters) 
     FROM activities a 
     JOIN activity_tags at2 ON a.id = at2.activity_id 
     WHERE at2.tag_id = t.id) as totaal_meters
FROM event_tags t
LEFT JOIN visit_tags vt ON t.id = vt.tag_id
LEFT JOIN activity_tags at ON t.id = at.tag_id
GROUP BY t.id, t.name, t.start_date, t.end_date;

-- ============================================
-- LOCATIE NAMEN BEHEER
-- ============================================

-- Locatie een naam geven
UPDATE locations 
SET name = 'Thuis', city = 'Zwolle', country = 'Nederland'
WHERE place_id = 'ChIJdapJY0Tfx0cRelHsZwUUmG4';

UPDATE locations 
SET name = 'Werk - Kantoor', city = 'Zwolle', country = 'Nederland'
WHERE semantic_type = 'WORK' AND city IS NULL;

-- Bulk update: alle HOME locaties labelen
UPDATE locations 
SET name = 'Thuis'
WHERE semantic_type = 'HOME' AND name IS NULL;

-- Locaties zonder naam vinden
SELECT 
    place_id,
    latitude,
    longitude,
    semantic_type,
    (SELECT COUNT(*) FROM visits WHERE location_id = l.id) as aantal_bezoeken
FROM locations l
WHERE name IS NULL
ORDER BY aantal_bezoeken DESC
LIMIT 20;

-- Meest bezochte locaties (voor naamgeving)
SELECT 
    l.id,
    l.place_id,
    l.latitude,
    l.longitude,
    l.name,
    l.semantic_type,
    COUNT(v.id) as bezoeken,
    SUM(v.duration_minutes) as totaal_minuten
FROM locations l
JOIN visits v ON l.id = v.location_id
GROUP BY l.id
ORDER BY bezoeken DESC
LIMIT 50;

-- ============================================
-- GEAVANCEERDE QUERIES
-- ============================================

-- Reis statistieken per vervoerstype
SELECT 
    activity_type,
    COUNT(*) as aantal,
    ROUND(SUM(distance_meters) / 1000, 1) as totaal_km,
    ROUND(AVG(distance_meters) / 1000, 2) as gem_km,
    ROUND(SUM(duration_minutes) / 60, 1) as totaal_uren
FROM activities
WHERE activity_type IS NOT NULL
GROUP BY activity_type
ORDER BY totaal_km DESC;

-- Locaties bezocht in een specifiek land (vereist reverse geocoding)
SELECT 
    l.name,
    l.city,
    COUNT(v.id) as bezoeken,
    SUM(v.duration_minutes) as totaal_minuten
FROM visits v
JOIN locations l ON v.location_id = l.id
WHERE l.country = 'Zweden'
GROUP BY l.id, l.name, l.city
ORDER BY bezoeken DESC;

-- Tijd doorgebracht per semantic type per maand
SELECT 
    year,
    month,
    semantic_type,
    COUNT(*) as bezoeken,
    SUM(duration_minutes) as totaal_minuten,
    ROUND(SUM(duration_minutes) / 60, 1) as totaal_uren
FROM visits
WHERE year = 2021
GROUP BY year, month, semantic_type
ORDER BY year, month, totaal_minuten DESC;

-- Nieuwe locaties per maand (eerste bezoek)
SELECT 
    year,
    month,
    COUNT(DISTINCT location_id) as nieuwe_locaties
FROM visits v
WHERE NOT EXISTS (
    SELECT 1 FROM visits v2 
    WHERE v2.location_id = v.location_id 
    AND v2.start_time < v.start_time
)
GROUP BY year, month
ORDER BY year, month;

-- ============================================
-- STORED PROCEDURES
-- ============================================

DELIMITER //

-- Procedure: Tag visits/activities voor een periode
CREATE PROCEDURE tag_period(
    IN p_tag_name VARCHAR(255),
    IN p_description TEXT,
    IN p_start_date DATE,
    IN p_end_date DATE,
    IN p_color VARCHAR(7)
)
BEGIN
    DECLARE v_tag_id INT;
    
    -- Maak of update tag
    INSERT INTO event_tags (name, description, start_date, end_date, color)
    VALUES (p_tag_name, p_description, p_start_date, p_end_date, p_color)
    ON DUPLICATE KEY UPDATE 
        description = p_description,
        start_date = p_start_date,
        end_date = p_end_date,
        color = p_color;
    
    SELECT id INTO v_tag_id FROM event_tags WHERE name = p_tag_name;
    
    -- Koppel visits
    INSERT IGNORE INTO visit_tags (visit_id, tag_id)
    SELECT id, v_tag_id FROM visits
    WHERE date BETWEEN p_start_date AND p_end_date;
    
    -- Koppel activities
    INSERT IGNORE INTO activity_tags (activity_id, tag_id)
    SELECT id, v_tag_id FROM activities
    WHERE date BETWEEN p_start_date AND p_end_date;
    
    SELECT 
        v_tag_id as tag_id,
        (SELECT COUNT(*) FROM visit_tags WHERE tag_id = v_tag_id) as visits_tagged,
        (SELECT COUNT(*) FROM activity_tags WHERE tag_id = v_tag_id) as activities_tagged;
END //

-- Procedure: Periode rapport
CREATE PROCEDURE period_report(
    IN p_start_date DATE,
    IN p_end_date DATE
)
BEGIN
    -- Basisstatistieken
    SELECT 
        'Periode' as label,
        CONCAT(p_start_date, ' t/m ', p_end_date) as waarde
    UNION ALL
    SELECT 'Aantal dagen', DATEDIFF(p_end_date, p_start_date) + 1
    UNION ALL
    SELECT 'Actieve dagen', COUNT(DISTINCT date) FROM visits WHERE date BETWEEN p_start_date AND p_end_date
    UNION ALL
    SELECT 'Aantal visits', COUNT(*) FROM visits WHERE date BETWEEN p_start_date AND p_end_date
    UNION ALL
    SELECT 'Aantal verplaatsingen', COUNT(*) FROM activities WHERE date BETWEEN p_start_date AND p_end_date
    UNION ALL
    SELECT 'Totaal km', ROUND(SUM(distance_meters)/1000, 1) FROM activities WHERE date BETWEEN p_start_date AND p_end_date;
    
    -- Top 10 locaties
    SELECT 
        COALESCE(l.name, l.place_id, 'Onbekend') as locatie,
        l.semantic_type,
        COUNT(*) as bezoeken,
        SUM(v.duration_minutes) as totaal_minuten
    FROM visits v
    LEFT JOIN locations l ON v.location_id = l.id
    WHERE v.date BETWEEN p_start_date AND p_end_date
    GROUP BY v.location_id, l.name, l.place_id, l.semantic_type
    ORDER BY bezoeken DESC
    LIMIT 10;
END //

DELIMITER ;

-- Gebruik van de procedures:
-- CALL tag_period('2021 Vakantie Zweden', 'Camper trip', '2021-07-10', '2021-07-28', '#4CAF50');
-- CALL period_report('2021-07-01', '2021-07-31');
