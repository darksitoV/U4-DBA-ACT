-- Lab 4.6 PostgreSQL: metricas, validacion e incidente controlado
-- Uso: docker exec dba-u4-pg psql -U postgres -d bdventas -X -f /tmp/metricas_pg.sql
\echo === Version y tamano ===
SELECT version();
SELECT pg_size_pretty(pg_database_size('bdventas')) AS tam_bd, pg_size_pretty(pg_total_relation_size('ventas')) AS tam_ventas_con_indices;
\echo === Conexiones y estado de sesiones ===
SELECT state, count(*) AS sesiones FROM pg_stat_activity WHERE datname = 'bdventas' GROUP BY state ORDER BY state;
SELECT current_setting('max_connections') AS max_connections;
\echo === Operaciones acumuladas y cache ===
SELECT xact_commit, xact_rollback, tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted, deadlocks,
       round(100.0 * blks_hit / NULLIF(blks_hit + blks_read, 0), 2) AS pct_cache_hit
FROM pg_stat_database WHERE datname = 'bdventas';
\echo === Tuplas vivas y muertas en ventas ===
SELECT relname, n_live_tup, n_dead_tup, last_vacuum, last_autovacuum, last_analyze FROM pg_stat_user_tables WHERE relname = 'ventas';
\echo === Uso de indices ===
SELECT indexrelname, idx_scan, pg_size_pretty(pg_relation_size(indexrelid)) AS tam FROM pg_stat_user_indexes WHERE relname = 'ventas' ORDER BY indexrelname;
\echo === VACUUM VERBOSE ANALYZE ===
VACUUM (VERBOSE, ANALYZE) ventas;
\echo === Estadisticas despues del VACUUM ===
SELECT relname, n_live_tup, n_dead_tup, last_vacuum, last_analyze FROM pg_stat_user_tables WHERE relname = 'ventas';