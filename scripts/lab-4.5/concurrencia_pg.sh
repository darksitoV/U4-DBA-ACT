#!/bin/bash
# Lab 4.5 PostgreSQL: bloqueo simple y deadlock controlado (ejecutar dentro del contenedor)
# Uso: docker exec dba-u4-pg bash /tmp/concurrencia_pg.sh
Q="psql -U postgres -d bdventas -X"

echo "=== Estado inicial de las filas 1 y 2 ==="
$Q -c "SELECT id, importe FROM ventas WHERE id IN (1,2) ORDER BY id;"

echo "=== Prueba A: bloqueo simple ==="
$Q -c "BEGIN; UPDATE ventas SET importe = importe + 10 WHERE id = 1; SELECT pg_sleep(5); ROLLBACK;" > /tmp/a_s1.txt 2>&1 &
sleep 1
( $Q -c "\timing on" -c "BEGIN; UPDATE ventas SET importe = importe + 5 WHERE id = 1; ROLLBACK;" > /tmp/a_s2.txt 2>&1 ) &
sleep 2
echo "--- Sesion 3: pg_stat_activity mientras la sesion 2 espera ---"
$Q -c "SELECT pid, wait_event_type, wait_event, state, now() - query_start AS espera, left(query, 60) AS query FROM pg_stat_activity WHERE datname = 'bdventas' AND wait_event_type = 'Lock';"
$Q -c "SELECT locktype, mode, granted, pid FROM pg_locks WHERE locktype IN ('transactionid','tuple') ORDER BY granted, pid;"
wait
echo "--- Salida sesion 1 ---"; cat /tmp/a_s1.txt
echo "--- Salida sesion 2 (tardo hasta que la sesion 1 hizo ROLLBACK) ---"; cat /tmp/a_s2.txt

echo "=== Prueba B: deadlock controlado ==="
$Q -c "BEGIN; UPDATE ventas SET importe = importe + 1 WHERE id = 1; SELECT pg_sleep(2); UPDATE ventas SET importe = importe + 1 WHERE id = 2; ROLLBACK;" > /tmp/b_s1.txt 2>&1 &
$Q -c "BEGIN; UPDATE ventas SET importe = importe + 1 WHERE id = 2; SELECT pg_sleep(2); UPDATE ventas SET importe = importe + 1 WHERE id = 1; ROLLBACK;" > /tmp/b_s2.txt 2>&1 &
wait
echo "--- Salida sesion 1 ---"; cat /tmp/b_s1.txt
echo "--- Salida sesion 2 ---"; cat /tmp/b_s2.txt

echo "=== Estado final de las filas 1 y 2 (debe ser igual al inicial) ==="
$Q -c "SELECT id, importe FROM ventas WHERE id IN (1,2) ORDER BY id;"
$Q -c "SELECT deadlocks FROM pg_stat_database WHERE datname = 'bdventas';"