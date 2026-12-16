-- Laboratorio 4.3: Diseno y evaluacion de indices en PostgreSQL
\timing on

-- 1. Busquedas ANTES de indices secundarios
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, fecha_venta, importe
FROM ventas
WHERE idcliente = 101;

EXPLAIN (ANALYZE, BUFFERS)
SELECT id, idcliente, importe
FROM ventas
WHERE estado = 'Pagada'
  AND fecha_venta >= DATE '2026-01-01'
  AND fecha_venta <  DATE '2026-02-01';

-- Insercion de 2,000 registros de prueba SIN indices secundarios (solo PK)
SELECT pg_size_pretty(pg_indexes_size('ventas')) AS tamano_indices_solo_pk;

INSERT INTO ventas (idcliente, fecha_venta, importe, estado, ciudad)
SELECT
    floor(random() * 2000 + 1)::INT,
    DATE '2025-01-01' + floor(random() * 699)::INT,
    round((random() * 14950 + 50)::NUMERIC, 2),
    (ARRAY['Pagada', 'Pendiente'])[floor(random() * 2 + 1)::INT],
    (ARRAY['Culiacan', 'Los Mochis', 'Guasave', 'Guamuchil', 'Mazatlan'])[floor(random() * 5 + 1)::INT]
FROM generate_series(1, 2000);

DELETE FROM ventas WHERE id > 50000;
SELECT setval(pg_get_serial_sequence('ventas', 'id'), 50000);

-- 2. Creacion de indice simple y compuesto recomendados
CREATE INDEX idx_ventas_cliente ON ventas(idcliente);
CREATE INDEX idx_ventas_estado_fecha ON ventas(estado, fecha_venta);
ANALYZE ventas;

SELECT pg_size_pretty(pg_indexes_size('ventas')) AS tamano_indices_recomendados;

-- 3. Repetir consultas DESPUES de crear indices
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, fecha_venta, importe
FROM ventas
WHERE idcliente = 101;

EXPLAIN (ANALYZE, BUFFERS)
SELECT id, idcliente, importe
FROM ventas
WHERE estado = 'Pagada'
  AND fecha_venta >= DATE '2026-01-01'
  AND fecha_venta <  DATE '2026-02-01';

-- 4. Medir costo de escritura con 2 indices secundarios vs 5 indices secundarios
INSERT INTO ventas (idcliente, fecha_venta, importe, estado, ciudad)
SELECT
    floor(random() * 2000 + 1)::INT,
    DATE '2025-01-01' + floor(random() * 699)::INT,
    round((random() * 14950 + 50)::NUMERIC, 2),
    (ARRAY['Pagada', 'Pendiente'])[floor(random() * 2 + 1)::INT],
    (ARRAY['Culiacan', 'Los Mochis', 'Guasave', 'Guamuchil', 'Mazatlan'])[floor(random() * 5 + 1)::INT]
FROM generate_series(1, 2000);

DELETE FROM ventas WHERE id > 50000;
SELECT setval(pg_get_serial_sequence('ventas', 'id'), 50000);

CREATE INDEX idx_tmp_ciudad ON ventas(ciudad);
CREATE INDEX idx_tmp_importe ON ventas(importe);
CREATE INDEX idx_tmp_fecha ON ventas(fecha_venta);

SELECT pg_size_pretty(pg_indexes_size('ventas')) AS tamano_indices_sobrecargados;

INSERT INTO ventas (idcliente, fecha_venta, importe, estado, ciudad)
SELECT
    floor(random() * 2000 + 1)::INT,
    DATE '2025-01-01' + floor(random() * 699)::INT,
    round((random() * 14950 + 50)::NUMERIC, 2),
    (ARRAY['Pagada', 'Pendiente'])[floor(random() * 2 + 1)::INT],
    (ARRAY['Culiacan', 'Los Mochis', 'Guasave', 'Guamuchil', 'Mazatlan'])[floor(random() * 5 + 1)::INT]
FROM generate_series(1, 2000);

-- Limpiar indices temporales y filas de prueba para dejar base limpia con 50,000 registros
DROP INDEX idx_tmp_ciudad;
DROP INDEX idx_tmp_importe;
DROP INDEX idx_tmp_fecha;
DELETE FROM ventas WHERE id > 50000;
SELECT setval(pg_get_serial_sequence('ventas', 'id'), 50000);
ANALYZE ventas;

SELECT COUNT(*) AS total_final_ventas FROM ventas;
SELECT indexname, indexdef FROM pg_indexes WHERE tablename = 'ventas' ORDER BY indexname;
