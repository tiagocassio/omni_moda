-- Install pgvector in template1 so every database created later on this
-- instance (development, test and the Solid Queue/Cache/Cable databases)
-- inherits the extension, even when the application role is not a superuser.
\connect template1
CREATE EXTENSION IF NOT EXISTS vector;
