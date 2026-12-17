#!/bin/bash
# Lab 4.6 PostgreSQL: incidente controlado de consulta lenta (ejecutar dentro del contenedor)
Q="psql -U postgres -d bdventas -X"
echo "=== Deteccion del incidente: consulta lenta en segundo plano ==="
$Q -c "SELECT count(*), pg_sleep(8) FROM ventas a CROSS JOIN (SELECT 1 FROM generate_series(1,3)) b WHERE a.estado = 'Pagada';" > /tmp/lenta.txt 2>&1 &
sleep 2
echo "--- Paso 1 y 2: sesiones activas y duracion ---"
$Q -c "SELECT pid, state, wait_event_type, wait_event, now() - query_start AS duracion, left(query, 70) AS query FROM pg_stat_activity WHERE datname = 'bdventas' AND state = 'active' AND pid <> pg_backend_pid() ORDER BY duracion DESC;"
echo "--- Paso 3: bloqueos ---"
$Q -c "SELECT count(*) AS esperas_por_lock FROM pg_stat_activity WHERE wait_event_type = 'Lock';"
echo "--- Paso 4: plan con EXPLAIN (ANALYZE, BUFFERS) ---"
$Q -c "EXPLAIN (ANALYZE, BUFFERS) SELECT count(*) FROM ventas a CROSS JOIN (SELECT 1 FROM generate_series(1,3)) b WHERE a.estado = 'Pagada';"
echo "--- Paso 5: mitigacion con pg_cancel_backend ---"
$Q -c "SELECT pg_cancel_backend(pid) AS cancelada FROM pg_stat_activity WHERE datname = 'bdventas' AND query LIKE '%pg_sleep(8)%' AND pid <> pg_backend_pid();"
wait
echo "--- Salida de la sesion lenta ---"; cat /tmp/lenta.txt
echo "--- Paso 6: verificacion ---"
$Q -c "SELECT count(*) AS activas_lentas FROM pg_stat_activity WHERE datname = 'bdventas' AND query LIKE '%pg_sleep(8)%' AND state = 'active' AND pid <> pg_backend_pid();"