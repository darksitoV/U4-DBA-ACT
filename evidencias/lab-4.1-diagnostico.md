# Laboratorio 4.1: Diagnóstico inicial

Integrante: Genaro Isaac Cárdenas Soto (@darksitoV)
Scripts: scripts/lab-4.1/diagnostico_pg.sql y scripts/lab-4.1/diagnostico_mongo.js
Salidas crudas: evidencias/salidas/lab-4.1-pg.txt y evidencias/salidas/lab-4.1-mongo.txt

## Ficha de práctica

| Elemento | Registro del estudiante |
| :--- | :--- |
| Motor y versión | PostgreSQL 16.15 (Debian 16.15-1.pgdg13+2) y MongoDB 7.0.43 Community |
| Fecha / equipo | 2026-12-16 / Equipo local Windows con Podman (contenedores `dba-u4-pg` y `dba-u4-mongo`) |
| Objetivo de la prueba | Medir la línea base de desempeño (tiempo, planes, throughput, sesiones, tamaño y caché) sobre 50,000 ventas sin índices secundarios |
| Comando o consulta ejecutada | `SELECT * FROM ventas WHERE idcliente = 101` con `EXPLAIN (ANALYZE, BUFFERS)` y `db.Ventas.find({idcliente: 101}).explain("executionStats")` |
| Resultado antes | Sin índices secundarios ambos motores recorren las 50,000 ventas completas (3.521 ms en PostgreSQL; 29 ms en MongoDB) |
| Cambio aplicado | Ninguno todavía (levantamiento de línea base inicial) |
| Resultado después | Quedan documentados los tiempos, buffers, tamaños y tasas de consultas por segundo antes de optimizar |
| Interpretación y conclusión | El filtro por `idcliente` obliga a un escaneo completo en ambos gestores; hace falta optimizar consultas y agregar índices selectivos |
| Evidencia (archivo) | evidencias/salidas/lab-4.1-pg.txt, evidencias/salidas/lab-4.1-mongo.txt y capturas 01 y 02 |

## 1. Plan de ejecución y tiempo de respuesta por cliente

En PostgreSQL (`bdventas`, tabla `ventas`) la consulta `EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM ventas WHERE idcliente = 101;` generó un `Seq Scan on ventas`:
* Tiempo de planeación: 0.404 ms (77 buffers en caché compartida).
* Tiempo de ejecución: 3.521 ms.
* Filas estimadas vs reales: estimó 37 y devolvió 32; descartó 49,968 filas por filtro.
* Lectura de bloques: `Buffers: shared hit=422` (todos resueltos desde memoria compartida porque la tabla ya estaba en RAM tras la carga).

En MongoDB (`BDventas`, colección `Ventas`) `db.Ventas.find({idcliente: 101}).explain("executionStats")` mostró etapa `COLLSCAN`:
* Tiempo de ejecución: 29 ms.
* Claves de índice examinadas (`totalKeysExamined`): 0.
* Documentos examinados (`totalDocsExamined`): 50,000 para devolver 20 documentos (`nReturned: 20`).

## 2. Medición de throughput

En PostgreSQL se tomaron dos muestras de `pg_stat_database` separadas por 5 consultas rápidas y `pg_sleep(2)`:
* Muestra 1 (08:13:10.851845 UTC): `xact_commit = 35`, `tup_returned = 644357`.
* Muestra 2 (08:13:12.869908 UTC): `xact_commit = 44`, `tup_returned = 944547`.
* Diferencia en 2.018 segundos: 9 transacciones confirmadas (aproximadamente 4.46 transacciones por segundo) y 300,190 tuplas recorridas en el intervalo por los escaneos secuenciales.

En MongoDB se tomaron dos lecturas de `db.serverStatus().opcounters` ejecutando 10 búsquedas por cliente y esperando 2 segundos:
* Intervalo medido: 2.28 segundos.
* `opcounters.query` pasó de 13 a 23 (10 consultas completadas).
* Throughput calculado: 4.39 consultas por segundo en esa carga controlada.

## 3. Sesiones, conexiones, almacenamiento y caché

| Métrica | PostgreSQL 16.15 (`bdventas`) | MongoDB 7.0.43 (`BDventas`) |
| :--- | :--- | :--- |
| Tamaño base / tabla | BD 12 MB / tabla `ventas` 4520 kB | dataSize 5,394,994 B (5.15 MB) / storageSize 1,826,816 B (1.74 MB) |
| Tamaño de índices iniciales | Incluido en relación (solo PK `ventas_pkey`) | 536,576 B (524 KB, solo índice `_id_`) |
| Sesiones / conexiones | 1 sesión activa (`pid = 75`, usuario `postgres`, sin esperas) | 4 conexiones actuales, 2 activas, 96,764 disponibles, 0 rechazadas |
| Memoria y caché | `shared_buffers = 128MB` | RAM residente 155 MB, virtual 566 MB; caché WiredTiger 7,391,752 B usados de 3.43 GB máx (212 páginas leídas, 10 escritas) |

## 4. Dos hipótesis de cuello de botella

Hipótesis 1 (índice ausente en `idcliente` y columnas de filtro frecuente):
Actualmente consultar 20 o 32 registros obliga a leer los 50,000 registros completos (`Seq Scan` con 49,968 descartados en PostgreSQL y `COLLSCAN` de 50,000 documentos en MongoDB). Con pocos usuarios tarda entre 3.5 ms y 29 ms, pero al crecer la tabla a millones de filas o recibir decenas de consultas simultáneas, el CPU y las lecturas de disco se dispararían. Se confirmará observando `Seq Scan` o `COLLSCAN` con alto `Rows Removed by Filter` o `totalDocsExamined`, y verificando cómo cae el costo tras crear el índice en `idcliente`.

Hipótesis 2 (saturación de memoria o contención por lecturas físicas bajo concurrencia):
Con 4.5 MB de datos todo cabe en los 128 MB de `shared_buffers` (`shared hit=422`, `read=0`) y en la caché de WiredTiger. Si el conjunto de trabajo supera la RAM asignada al motor, las páginas tendrían que leerse desde disco. Se confirmará viendo aumentar `shared read` en `EXPLAIN (ANALYZE, BUFFERS)`, crecimiento rápido de `pages read into cache` en `wiredTiger.cache` y esperas de I/O en `pg_stat_activity`.

## 5. Conclusión

La base `bdventas` / `BDventas` tiene un tamaño pequeño en memoria hoy (4.5 MB en PostgreSQL y 1.74 MB comprimidos en disco con WiredTiger), pero la falta de índices secundarios ya obliga a recorrer las 50,000 ventas en cada consulta puntual por cliente. Antes de agregar índices en el Lab 4.3, el siguiente paso es probar qué tanto mejora reescribiendo mejor las consultas en el Lab 4.2.

## 6. Capturas de consola

![Carga inicial de 50,000 registros en PostgreSQL y MongoDB](capturas/01-setup-50000-registros.png)

Nota sobre la segunda captura: se tomó después de terminar los índices del Lab 4.3, por lo que `tam_ventas` marca 5,776 kB incluyendo esos índices frente a los 4,520 kB iniciales sin índices guardados en `lab-4.1-pg.txt`.

![Métricas de diagnóstico inicial en PostgreSQL y MongoDB](capturas/02-lab41-metricas-pg-mongo.png)
