CREATE EXTENSION IF NOT EXISTS postgis;
CREATE TABLE IF NOT EXISTS unified_stops (
    stop_uid text PRIMARY KEY,
    operator_code text NOT NULL,
    mode text NOT NULL CHECK(mode IN ('BUS','METRO','LIGHT_RAIL','TRA')),
    name_zh text NOT NULL,
    direction_hint text,
    bearing smallint CHECK (bearing BETWEEN 0 AND 359),
    location geography(Point,4326) NOT NULL,
    has_elevator boolean,
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_unified_stops_geo ON unified_stops USING gist(location);
CREATE TABLE IF NOT EXISTS transfer_links (
    from_stop_uid text REFERENCES unified_stops(stop_uid),
    to_stop_uid text REFERENCES unified_stops(stop_uid),
    walking_meters int NOT NULL CHECK(walking_meters>=0),
    normal_walk_seconds int NOT NULL CHECK(normal_walk_seconds>=0),
    accessible_walk_seconds int CHECK(accessible_walk_seconds>=0),
    is_indoor boolean NOT NULL DEFAULT false,
    verified_at timestamptz,
    PRIMARY KEY(from_stop_uid,to_stop_uid)
);
CREATE TABLE IF NOT EXISTS route_stops (
    route_key text NOT NULL,
    pattern_uid text NOT NULL,
    direction int NOT NULL,
    seq int NOT NULL,
    stop_uid text NOT NULL REFERENCES unified_stops(stop_uid),
    PRIMARY KEY(route_key,pattern_uid,direction,seq)
);
CREATE INDEX IF NOT EXISTS idx_route_stops_uid ON route_stops(stop_uid);
