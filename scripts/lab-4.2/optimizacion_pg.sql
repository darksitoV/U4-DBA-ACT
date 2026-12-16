-- Laboratorio 4.2: Optimizacion comparativa en PostgreSQL (sin indices secundarios)

-- 1. Consulta sin optimizar: funcion sobre la columna de fecha y SELECT *
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM ventas
WHERE TO_CHAR(fecha_venta, 'YYYY-MM') = '2026-01'
  AND estado = 'Pagada';

-- 2. Consulta reescrita: filtro por rango directo y proyeccion minima
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, idcliente, importe
FROM ventas
WHERE fecha_venta >= DATE '2026-01-01'
  AND fecha_venta <  DATE '2026-02-01'
  AND estado = 'Pagada';

-- 3. Actualizar estadisticas del optimizador y verificar pg_stat_user_tables
ANALYZE ventas;

SELECT relname, n_live_tup, last_analyze, last_autoanalyze
FROM pg_stat_user_tables
WHERE relname = 'ventas';

-- 4. Repetir consulta reescrita despues de ANALYZE
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, idcliente, importe
FROM ventas
WHERE fecha_venta >= DATE '2026-01-01'
  AND fecha_venta <  DATE '2026-02-01'
  AND estado = 'Pagada';

-- 5. Comparativa de paginacion sobre 50,000 filas: OFFSET alto vs clave (keyset)
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, fecha_venta, importe
FROM ventas
ORDER BY id
OFFSET 40000 LIMIT 100;

EXPLAIN (ANALYZE, BUFFERS)
SELECT id, fecha_venta, importe
FROM ventas
WHERE id > 40000
ORDER BY id
LIMIT 100;
