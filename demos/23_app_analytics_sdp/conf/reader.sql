-- A read-only login for the pipeline, the way you would grant one on a read replica.
CREATE ROLE app_reader LOGIN PASSWORD 'app_reader';
GRANT USAGE ON SCHEMA public TO app_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO app_reader;
