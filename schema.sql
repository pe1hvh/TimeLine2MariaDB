-- ============================================
-- Google Timeline Database Schema voor MariaDB
-- ============================================

CREATE DATABASE IF NOT EXISTS timeline_db 
CHARACTER SET utf8mb4 
COLLATE utf8mb4_unicode_ci;

USE timeline_db;

-- ============================================
-- LOOKUP TABELLEN
-- ============================================

-- Locaties met namen (voor herkenning en labeling)
CREATE TABLE locations (
    id INT AUTO_INCREMENT PRIMARY KEY,
    place_id VARCHAR(255) UNIQUE,
    latitude DECIMAL(10, 7),
    longitude DECIMAL(10, 7),
    name VARCHAR(255),                    -- Handmatige naam of reverse geocoded
    semantic_type VARCHAR(50),            -- HOME, WORK, UNKNOWN, etc.
    address VARCHAR(500),
    city VARCHAR(100),
    country VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    INDEX idx_place_id (place_id),
    INDEX idx_coords (latitude, longitude),
    INDEX idx_semantic_type (semantic_type)
);

-- Event tags (voor vakantie, reizen, etc.)
CREATE TABLE event_tags (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(255) NOT NULL,           -- "2021 Vakantie Zweden"
    description TEXT,
    start_date DATE,
    end_date DATE,
    color VARCHAR(7),                     -- Hex kleur voor UI
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_dates (start_date, end_date),
    INDEX idx_name (name)
);

-- Activiteit types
CREATE TABLE activity_types (
    id INT AUTO_INCREMENT PRIMARY KEY,
    type_code VARCHAR(50) UNIQUE NOT NULL,  -- IN_VEHICLE, WALKING, CYCLING, etc.
    display_name VARCHAR(100),
    icon VARCHAR(50)
);

-- Standaard activiteit types invoegen
INSERT INTO activity_types (type_code, display_name, icon) VALUES
('WALKING', 'Lopen', 'walking'),
('RUNNING', 'Hardlopen', 'running'),
('CYCLING', 'Fietsen', 'bicycle'),
('IN_VEHICLE', 'In voertuig', 'car'),
('IN_ROAD_VEHICLE', 'In wegvoertuig', 'car'),
('IN_RAIL_VEHICLE', 'In trein', 'train'),
('IN_PASSENGER_VEHICLE', 'Als passagier', 'car'),
('IN_BUS', 'In bus', 'bus'),
('IN_TRAM', 'In tram', 'tram'),
('IN_FERRY', 'Op veerboot', 'ship'),
('IN_AIRPLANE', 'In vliegtuig', 'plane'),
('STILL', 'Stilstaand', 'pause'),
('TILTING', 'Kantelen', 'phone'),
('UNKNOWN', 'Onbekend', 'question'),
('UNKNOWN_ACTIVITY_TYPE', 'Onbekend', 'question');

-- ============================================
-- HOOFDTABELLEN - SEMANTIC SEGMENTS
-- ============================================

-- Bezoeken (visits)
CREATE TABLE visits (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    
    -- Tijdgegevens
    start_time DATETIME(3) NOT NULL,
    end_time DATETIME(3) NOT NULL,
    timezone_offset_minutes INT,
    
    -- Afgeleide tijdvelden voor snelle queries
    year SMALLINT GENERATED ALWAYS AS (YEAR(start_time)) STORED,
    month TINYINT GENERATED ALWAYS AS (MONTH(start_time)) STORED,
    week TINYINT GENERATED ALWAYS AS (WEEK(start_time, 1)) STORED,  -- ISO week
    day_of_month TINYINT GENERATED ALWAYS AS (DAY(start_time)) STORED,
    day_of_week TINYINT GENERATED ALWAYS AS (DAYOFWEEK(start_time)) STORED,
    date DATE GENERATED ALWAYS AS (DATE(start_time)) STORED,
    
    -- Duur in minuten
    duration_minutes INT GENERATED ALWAYS AS (TIMESTAMPDIFF(MINUTE, start_time, end_time)) STORED,
    
    -- Locatie
    location_id INT,
    place_id VARCHAR(255),
    latitude DECIMAL(10, 7),
    longitude DECIMAL(10, 7),
    
    -- Metadata
    hierarchy_level INT DEFAULT 0,
    probability DECIMAL(5, 4),
    semantic_type VARCHAR(50),
    
    -- Relaties
    FOREIGN KEY (location_id) REFERENCES locations(id),
    
    -- Indexen voor periode queries
    INDEX idx_start_time (start_time),
    INDEX idx_year_month (year, month),
    INDEX idx_year_week (year, week),
    INDEX idx_date (date),
    INDEX idx_location (location_id),
    INDEX idx_place_id (place_id),
    INDEX idx_semantic_type (semantic_type)
);

-- Activiteiten/verplaatsingen
CREATE TABLE activities (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    
    -- Tijdgegevens
    start_time DATETIME(3) NOT NULL,
    end_time DATETIME(3) NOT NULL,
    timezone_offset_minutes INT,
    
    -- Afgeleide tijdvelden
    year SMALLINT GENERATED ALWAYS AS (YEAR(start_time)) STORED,
    month TINYINT GENERATED ALWAYS AS (MONTH(start_time)) STORED,
    week TINYINT GENERATED ALWAYS AS (WEEK(start_time, 1)) STORED,
    day_of_month TINYINT GENERATED ALWAYS AS (DAY(start_time)) STORED,
    day_of_week TINYINT GENERATED ALWAYS AS (DAYOFWEEK(start_time)) STORED,
    date DATE GENERATED ALWAYS AS (DATE(start_time)) STORED,
    
    -- Duur in minuten
    duration_minutes INT GENERATED ALWAYS AS (TIMESTAMPDIFF(MINUTE, start_time, end_time)) STORED,
    
    -- Start locatie
    start_latitude DECIMAL(10, 7),
    start_longitude DECIMAL(10, 7),
    start_location_id INT,
    
    -- Eind locatie
    end_latitude DECIMAL(10, 7),
    end_longitude DECIMAL(10, 7),
    end_location_id INT,
    
    -- Activiteit details
    activity_type VARCHAR(50),
    activity_type_id INT,
    probability DECIMAL(5, 4),
    distance_meters DECIMAL(12, 2),
    
    -- Relaties
    FOREIGN KEY (start_location_id) REFERENCES locations(id),
    FOREIGN KEY (end_location_id) REFERENCES locations(id),
    FOREIGN KEY (activity_type_id) REFERENCES activity_types(id),
    
    -- Indexen
    INDEX idx_start_time (start_time),
    INDEX idx_year_month (year, month),
    INDEX idx_year_week (year, week),
    INDEX idx_date (date),
    INDEX idx_activity_type (activity_type)
);

-- Timeline path punten (gedetailleerde route)
CREATE TABLE timeline_points (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    
    -- Tijdgegevens
    timestamp DATETIME(3) NOT NULL,
    
    -- Afgeleide tijdvelden
    year SMALLINT GENERATED ALWAYS AS (YEAR(timestamp)) STORED,
    month TINYINT GENERATED ALWAYS AS (MONTH(timestamp)) STORED,
    week TINYINT GENERATED ALWAYS AS (WEEK(timestamp, 1)) STORED,
    date DATE GENERATED ALWAYS AS (DATE(timestamp)) STORED,
    
    -- Locatie
    latitude DECIMAL(10, 7) NOT NULL,
    longitude DECIMAL(10, 7) NOT NULL,
    
    -- Segment referentie (optioneel)
    segment_start_time DATETIME(3),
    segment_end_time DATETIME(3),
    
    -- Indexen
    INDEX idx_timestamp (timestamp),
    INDEX idx_year_month (year, month),
    INDEX idx_date (date),
    INDEX idx_coords (latitude, longitude)
);

-- ============================================
-- RAW SIGNALS TABELLEN
-- ============================================

-- Positie data (GPS punten)
CREATE TABLE raw_positions (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    
    -- Tijdgegevens
    timestamp DATETIME(3) NOT NULL,
    
    -- Afgeleide tijdvelden
    year SMALLINT GENERATED ALWAYS AS (YEAR(timestamp)) STORED,
    month TINYINT GENERATED ALWAYS AS (MONTH(timestamp)) STORED,
    week TINYINT GENERATED ALWAYS AS (WEEK(timestamp, 1)) STORED,
    date DATE GENERATED ALWAYS AS (DATE(timestamp)) STORED,
    hour TINYINT GENERATED ALWAYS AS (HOUR(timestamp)) STORED,
    
    -- Locatie
    latitude DECIMAL(10, 7) NOT NULL,
    longitude DECIMAL(10, 7) NOT NULL,
    
    -- Metadata
    accuracy_meters INT,
    altitude_meters DECIMAL(8, 2),
    speed_mps DECIMAL(8, 3),              -- meters per seconde
    source VARCHAR(50),
    
    -- Indexen
    INDEX idx_timestamp (timestamp),
    INDEX idx_year_month (year, month),
    INDEX idx_date (date),
    INDEX idx_coords (latitude, longitude)
);

-- Activiteit records (bewegingsherkenning)
CREATE TABLE raw_activity_records (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    timestamp DATETIME(3) NOT NULL,
    
    -- Afgeleide tijdvelden
    year SMALLINT GENERATED ALWAYS AS (YEAR(timestamp)) STORED,
    month TINYINT GENERATED ALWAYS AS (MONTH(timestamp)) STORED,
    date DATE GENERATED ALWAYS AS (DATE(timestamp)) STORED,
    
    INDEX idx_timestamp (timestamp),
    INDEX idx_date (date)
);

-- Activiteit waarschijnlijkheden per record
CREATE TABLE raw_activity_probabilities (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    activity_record_id BIGINT NOT NULL,
    activity_type VARCHAR(50) NOT NULL,
    confidence DECIMAL(5, 4),
    
    FOREIGN KEY (activity_record_id) REFERENCES raw_activity_records(id) ON DELETE CASCADE,
    INDEX idx_record (activity_record_id),
    INDEX idx_type (activity_type)
);

-- ============================================
-- EVENT TAG KOPPELINGEN
-- ============================================

-- Koppeling visits aan event tags
CREATE TABLE visit_tags (
    visit_id BIGINT NOT NULL,
    tag_id INT NOT NULL,
    PRIMARY KEY (visit_id, tag_id),
    FOREIGN KEY (visit_id) REFERENCES visits(id) ON DELETE CASCADE,
    FOREIGN KEY (tag_id) REFERENCES event_tags(id) ON DELETE CASCADE
);

-- Koppeling activities aan event tags
CREATE TABLE activity_tags (
    activity_id BIGINT NOT NULL,
    tag_id INT NOT NULL,
    PRIMARY KEY (activity_id, tag_id),
    FOREIGN KEY (activity_id) REFERENCES activities(id) ON DELETE CASCADE,
    FOREIGN KEY (tag_id) REFERENCES event_tags(id) ON DELETE CASCADE
);

-- Koppeling raw_positions aan event tags
CREATE TABLE position_tags (
    position_id BIGINT NOT NULL,
    tag_id INT NOT NULL,
    PRIMARY KEY (position_id, tag_id),
    FOREIGN KEY (position_id) REFERENCES raw_positions(id) ON DELETE CASCADE,
    FOREIGN KEY (tag_id) REFERENCES event_tags(id) ON DELETE CASCADE
);

-- ============================================
-- FREQUENTE LOCATIES (uit userLocationProfile)
-- ============================================

CREATE TABLE frequent_places (
    id INT AUTO_INCREMENT PRIMARY KEY,
    place_id VARCHAR(255),
    latitude DECIMAL(10, 7),
    longitude DECIMAL(10, 7),
    label VARCHAR(50),                    -- HOME, WORK, etc.
    custom_name VARCHAR(255),             -- Eigen naam
    location_id INT,
    
    FOREIGN KEY (location_id) REFERENCES locations(id),
    INDEX idx_label (label)
);

-- ============================================
-- VIEWS VOOR MAKKELIJKE QUERIES
-- ============================================

-- View: Dagelijkse samenvatting
CREATE VIEW daily_summary AS
SELECT 
    date,
    year,
    month,
    week,
    day_of_week,
    COUNT(DISTINCT v.id) as visit_count,
    SUM(v.duration_minutes) as total_visit_minutes,
    (SELECT COUNT(*) FROM activities a WHERE a.date = v.date) as activity_count,
    (SELECT SUM(distance_meters) FROM activities a WHERE a.date = v.date) as total_distance_meters
FROM visits v
GROUP BY date, year, month, week, day_of_week;

-- View: Maandelijkse samenvatting
CREATE VIEW monthly_summary AS
SELECT 
    year,
    month,
    COUNT(DISTINCT v.id) as visit_count,
    COUNT(DISTINCT v.date) as active_days,
    SUM(v.duration_minutes) as total_visit_minutes,
    (SELECT COUNT(*) FROM activities a WHERE a.year = v.year AND a.month = v.month) as activity_count,
    (SELECT SUM(distance_meters) FROM activities a WHERE a.year = v.year AND a.month = v.month) as total_distance_meters
FROM visits v
GROUP BY year, month;

-- View: Locatie bezoeken met namen
CREATE VIEW visits_with_locations AS
SELECT 
    v.*,
    l.name as location_name,
    l.address,
    l.city,
    l.country
FROM visits v
LEFT JOIN locations l ON v.location_id = l.id;

-- View: Activiteiten met type namen
CREATE VIEW activities_detailed AS
SELECT 
    a.*,
    at.display_name as activity_display_name,
    sl.name as start_location_name,
    el.name as end_location_name
FROM activities a
LEFT JOIN activity_types at ON a.activity_type = at.type_code
LEFT JOIN locations sl ON a.start_location_id = sl.id
LEFT JOIN locations el ON a.end_location_id = el.id;
