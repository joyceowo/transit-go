-- NULL = not managed by the official directory, 2 = retired.
ALTER TABLE unified_stops ADD COLUMN IF NOT EXISTS missing_imports smallint
    CHECK (missing_imports BETWEEN 0 AND 2);
