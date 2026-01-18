#!/usr/bin/env python3
"""
Google Timeline JSON naar MariaDB Import Script

Gebruik:
    python import_timeline.py --file timeline.json --host localhost --user root --password secret

Of met configuratie bestand:
    python import_timeline.py --file timeline.json --config db_config.ini
"""

import json
import argparse
import re
from datetime import datetime
from decimal import Decimal
import mysql.connector
from mysql.connector import Error
from pathlib import Path


class TimelineImporter:
    def __init__(self, db_config):
        self.db_config = db_config
        self.conn = None
        self.cursor = None
        self.location_cache = {}  # place_id -> location_id
        self.activity_type_cache = {}  # type_code -> id
        
    def connect(self):
        """Maak database connectie"""
        try:
            self.conn = mysql.connector.connect(**self.db_config)
            self.cursor = self.conn.cursor(dictionary=True)
            print("✓ Database verbinding gemaakt")
            return True
        except Error as e:
            print(f"✗ Database fout: {e}")
            return False
    
    def close(self):
        """Sluit database connectie"""
        if self.cursor:
            self.cursor.close()
        if self.conn:
            self.conn.close()
            
    def parse_latlng(self, latlng_str):
        """
        Parse lat/lng string naar decimale waarden
        Formaat: "52.53198°, 6.1044436°" of "52.53198, 6.1044436"
        """
        if not latlng_str:
            return None, None
        
        # Verwijder graden symbool en splits
        clean = latlng_str.replace('°', '').strip()
        parts = clean.split(',')
        
        if len(parts) != 2:
            return None, None
            
        try:
            lat = Decimal(parts[0].strip())
            lng = Decimal(parts[1].strip())
            return lat, lng
        except:
            return None, None
    
    def parse_timestamp(self, ts_str):
        """
        Parse ISO timestamp string naar datetime
        Formaat: "2014-01-09T13:00:00.000+01:00"
        """
        if not ts_str:
            return None
            
        try:
            # Verwijder de timezone offset voor parsing
            # Python's datetime kan niet goed omgaan met +01:00 formaat
            if '+' in ts_str:
                ts_str = ts_str.rsplit('+', 1)[0]
            elif ts_str.endswith('Z'):
                ts_str = ts_str[:-1]
                
            # Probeer verschillende formaten
            for fmt in [
                '%Y-%m-%dT%H:%M:%S.%f',
                '%Y-%m-%dT%H:%M:%S',
                '%Y-%m-%d %H:%M:%S'
            ]:
                try:
                    return datetime.strptime(ts_str, fmt)
                except ValueError:
                    continue
                    
            return None
        except:
            return None
    
    def load_activity_types(self):
        """Laad activiteit types in cache"""
        self.cursor.execute("SELECT id, type_code FROM activity_types")
        for row in self.cursor.fetchall():
            self.activity_type_cache[row['type_code']] = row['id']
    
    def get_or_create_location(self, place_id, lat, lng, semantic_type=None):
        """Haal location_id op of maak nieuwe aan"""
        if not place_id:
            return None
            
        if place_id in self.location_cache:
            return self.location_cache[place_id]
        
        # Check of locatie al bestaat
        self.cursor.execute(
            "SELECT id FROM locations WHERE place_id = %s",
            (place_id,)
        )
        result = self.cursor.fetchone()
        
        if result:
            self.location_cache[place_id] = result['id']
            return result['id']
        
        # Maak nieuwe locatie aan
        self.cursor.execute("""
            INSERT INTO locations (place_id, latitude, longitude, semantic_type)
            VALUES (%s, %s, %s, %s)
        """, (place_id, lat, lng, semantic_type))
        
        location_id = self.cursor.lastrowid
        self.location_cache[place_id] = location_id
        return location_id
    
    def import_visit(self, segment):
        """Importeer een visit segment"""
        visit = segment.get('visit', {})
        top_candidate = visit.get('topCandidate', {})
        place_location = top_candidate.get('placeLocation', {})
        
        lat, lng = self.parse_latlng(place_location.get('latLng'))
        place_id = top_candidate.get('placeId')
        semantic_type = top_candidate.get('semanticType')
        
        # Get or create location
        location_id = self.get_or_create_location(place_id, lat, lng, semantic_type)
        
        self.cursor.execute("""
            INSERT INTO visits (
                start_time, end_time, timezone_offset_minutes,
                location_id, place_id, latitude, longitude,
                hierarchy_level, probability, semantic_type
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        """, (
            self.parse_timestamp(segment.get('startTime')),
            self.parse_timestamp(segment.get('endTime')),
            segment.get('startTimeTimezoneUtcOffsetMinutes'),
            location_id,
            place_id,
            lat,
            lng,
            visit.get('hierarchyLevel'),
            top_candidate.get('probability'),
            semantic_type
        ))
        
        return self.cursor.lastrowid
    
    def import_activity(self, segment):
        """Importeer een activity segment"""
        activity = segment.get('activity', {})
        top_candidate = activity.get('topCandidate', {})
        
        start_loc = activity.get('start', {})
        end_loc = activity.get('end', {})
        
        start_lat, start_lng = self.parse_latlng(start_loc.get('latLng'))
        end_lat, end_lng = self.parse_latlng(end_loc.get('latLng'))
        
        activity_type = top_candidate.get('type')
        activity_type_id = self.activity_type_cache.get(activity_type)
        
        self.cursor.execute("""
            INSERT INTO activities (
                start_time, end_time, timezone_offset_minutes,
                start_latitude, start_longitude,
                end_latitude, end_longitude,
                activity_type, activity_type_id, probability, distance_meters
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        """, (
            self.parse_timestamp(segment.get('startTime')),
            self.parse_timestamp(segment.get('endTime')),
            segment.get('startTimeTimezoneUtcOffsetMinutes'),
            start_lat,
            start_lng,
            end_lat,
            end_lng,
            activity_type,
            activity_type_id,
            top_candidate.get('probability'),
            activity.get('distanceMeters')
        ))
        
        return self.cursor.lastrowid
    
    def import_timeline_path(self, segment):
        """Importeer timeline path punten"""
        path = segment.get('timelinePath', [])
        segment_start = self.parse_timestamp(segment.get('startTime'))
        segment_end = self.parse_timestamp(segment.get('endTime'))
        
        for point in path:
            lat, lng = self.parse_latlng(point.get('point'))
            if lat is None:
                continue
                
            self.cursor.execute("""
                INSERT INTO timeline_points (
                    timestamp, latitude, longitude,
                    segment_start_time, segment_end_time
                ) VALUES (%s, %s, %s, %s, %s)
            """, (
                self.parse_timestamp(point.get('time')),
                lat,
                lng,
                segment_start,
                segment_end
            ))
    
    def import_raw_position(self, signal):
        """Importeer raw position data"""
        position = signal.get('position', {})
        lat, lng = self.parse_latlng(position.get('LatLng'))
        
        if lat is None:
            return None
            
        self.cursor.execute("""
            INSERT INTO raw_positions (
                timestamp, latitude, longitude,
                accuracy_meters, altitude_meters, speed_mps, source
            ) VALUES (%s, %s, %s, %s, %s, %s, %s)
        """, (
            self.parse_timestamp(position.get('timestamp')),
            lat,
            lng,
            position.get('accuracyMeters'),
            position.get('altitudeMeters'),
            position.get('speedMetersPerSecond'),
            position.get('source')
        ))
        
        return self.cursor.lastrowid
    
    def import_activity_record(self, signal):
        """Importeer activity record met waarschijnlijkheden"""
        record = signal.get('activityRecord', {})
        
        self.cursor.execute("""
            INSERT INTO raw_activity_records (timestamp)
            VALUES (%s)
        """, (self.parse_timestamp(record.get('timestamp')),))
        
        record_id = self.cursor.lastrowid
        
        # Importeer waarschijnlijkheden
        for activity in record.get('probableActivities', []):
            self.cursor.execute("""
                INSERT INTO raw_activity_probabilities (
                    activity_record_id, activity_type, confidence
                ) VALUES (%s, %s, %s)
            """, (
                record_id,
                activity.get('type'),
                activity.get('confidence')
            ))
        
        return record_id
    
    def import_frequent_places(self, places):
        """Importeer frequente locaties"""
        for place in places:
            lat, lng = self.parse_latlng(place.get('placeLocation'))
            place_id = place.get('placeId')
            label = place.get('label')
            
            # Get or create location
            location_id = self.get_or_create_location(place_id, lat, lng, label)
            
            self.cursor.execute("""
                INSERT INTO frequent_places (
                    place_id, latitude, longitude, label, location_id
                ) VALUES (%s, %s, %s, %s, %s)
                ON DUPLICATE KEY UPDATE label = VALUES(label)
            """, (place_id, lat, lng, label, location_id))
    
    def import_file(self, filepath, batch_size=1000):
        """
        Importeer een JSON bestand
        """
        print(f"\nImporteren van: {filepath}")
        
        with open(filepath, 'r', encoding='utf-8') as f:
            data = json.load(f)
        
        # Laad activity types cache
        self.load_activity_types()
        
        # Counters
        stats = {
            'visits': 0,
            'activities': 0,
            'timeline_points': 0,
            'raw_positions': 0,
            'activity_records': 0,
            'frequent_places': 0
        }
        
        # Import semantic segments
        segments = data.get('semanticSegments', [])
        print(f"  Verwerken van {len(segments)} semantic segments...")
        
        for i, segment in enumerate(segments):
            if 'visit' in segment:
                self.import_visit(segment)
                stats['visits'] += 1
            elif 'activity' in segment:
                self.import_activity(segment)
                stats['activities'] += 1
            
            if 'timelinePath' in segment:
                self.import_timeline_path(segment)
                stats['timeline_points'] += len(segment.get('timelinePath', []))
            
            # Commit in batches
            if (i + 1) % batch_size == 0:
                self.conn.commit()
                print(f"    {i + 1}/{len(segments)} segments verwerkt...")
        
        self.conn.commit()
        
        # Import raw signals
        signals = data.get('rawSignals', [])
        print(f"  Verwerken van {len(signals)} raw signals...")
        
        for i, signal in enumerate(signals):
            if 'position' in signal:
                self.import_raw_position(signal)
                stats['raw_positions'] += 1
            elif 'activityRecord' in signal:
                self.import_activity_record(signal)
                stats['activity_records'] += 1
            
            if (i + 1) % batch_size == 0:
                self.conn.commit()
                print(f"    {i + 1}/{len(signals)} signals verwerkt...")
        
        self.conn.commit()
        
        # Import frequent places (als aanwezig)
        user_profile = data.get('userLocationProfile', {})
        frequent_places = user_profile.get('frequentPlaces', [])
        if frequent_places:
            print(f"  Verwerken van {len(frequent_places)} frequente locaties...")
            self.import_frequent_places(frequent_places)
            stats['frequent_places'] = len(frequent_places)
            self.conn.commit()
        
        # Print statistieken
        print("\n✓ Import voltooid!")
        print(f"  - Visits: {stats['visits']}")
        print(f"  - Activities: {stats['activities']}")
        print(f"  - Timeline points: {stats['timeline_points']}")
        print(f"  - Raw positions: {stats['raw_positions']}")
        print(f"  - Activity records: {stats['activity_records']}")
        print(f"  - Frequent places: {stats['frequent_places']}")
        
        return stats


def main():
    parser = argparse.ArgumentParser(description='Import Google Timeline JSON naar MariaDB')
    parser.add_argument('--file', '-f', required=True, help='JSON bestand(en) om te importeren', nargs='+')
    parser.add_argument('--host', default='localhost', help='Database host')
    parser.add_argument('--port', type=int, default=3306, help='Database port')
    parser.add_argument('--user', '-u', default='root', help='Database gebruiker')
    parser.add_argument('--password', '-p', default='', help='Database wachtwoord')
    parser.add_argument('--database', '-d', default='timeline_db', help='Database naam')
    parser.add_argument('--batch-size', type=int, default=1000, help='Commit batch size')
    
    args = parser.parse_args()
    
    db_config = {
        'host': args.host,
        'port': args.port,
        'user': args.user,
        'password': args.password,
        'database': args.database,
        'charset': 'utf8mb4'
    }
    
    importer = TimelineImporter(db_config)
    
    if not importer.connect():
        return 1
    
    try:
        total_stats = {
            'visits': 0,
            'activities': 0,
            'timeline_points': 0,
            'raw_positions': 0,
            'activity_records': 0,
            'frequent_places': 0
        }
        
        for filepath in args.file:
            stats = importer.import_file(filepath, args.batch_size)
            for key in total_stats:
                total_stats[key] += stats.get(key, 0)
        
        if len(args.file) > 1:
            print("\n" + "="*50)
            print("TOTAAL:")
            for key, value in total_stats.items():
                print(f"  - {key}: {value}")
                
    finally:
        importer.close()
    
    return 0


if __name__ == '__main__':
    exit(main())
