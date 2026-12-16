-- Laboratorio 4.1: Diagnostico inicial en PostgreSQL (sin indices secundarios)
SELECT version();

-- 1. Tiempo de respuesta y plan de ejecucion por cliente
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM ventas WHERE idcliente = 101;

-- 2. Muestra 1 de contadores para throughput
SELECT now() AS muestra_1, datname, xact_commit, xact_rollback, tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted
FROM pg_stat_database
WHERE datname = current_database();

-- Carga controlada de 10 lecturas y pausa de 2 segundos
SELECT count(*) FROM ventas WHERE idcliente = 101;
SELECT count(*) FROM ventas WHERE idcliente = 102;
SELECT count(*) FROM ventas WHERE idcliente = 103;
SELECT count(*) FROM ventas WHERE idcliente = 104;
SELECT count(*) FROM ventas WHERE idcliente = 105;
SELECT pg_sleep(2);

-- Muestra 2 de contadores para throughput
SELECT now() AS muestra_2, datname, xact_commit, xact_rollback, tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted
FROM pg_stat_database
WHERE datname = current_database();

-- 3. Sesiones activas, tamanos y memoria compartida
SELECT pid, usename, state, wait_event_type, wait_event, left(query, 80) AS consulta
FROM pg_stat_activity
WHERE datname = current_database();

SELECT pg_size_pretty(pg_database_size(current_database())) AS tamano_bd,
       pg_size_pretty(pg_total_relation_size('ventas')) AS tamano_ventas;

SHOW shared_buffers;
