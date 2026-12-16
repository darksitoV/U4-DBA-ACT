# Laboratorio 4.2: Optimización comparativa de consultas

Integrante: Genaro Isaac Cárdenas Soto (@darksitoV)
Scripts: scripts/lab-4.2/optimizacion_pg.sql y scripts/lab-4.2/optimizacion_mongo.js
Salidas crudas: evidencias/salidas/lab-4.2-pg.txt y evidencias/salidas/lab-4.2-mongo.txt

## Ficha de práctica

| Elemento | Registro del estudiante |
| :--- | :--- |
| Motor y versión | PostgreSQL 16.15 y MongoDB 7.0.43 Community |
| Fecha / equipo | 2026-12-16 / Contenedores Podman `dba-u4-pg` y `dba-u4-mongo` (50,000 ventas) |
| Objetivo de la prueba | Medir el impacto de reescribir filtros de fecha por rango, proyectar solo columnas necesarias, actualizar estadísticas y usar paginación por clave |
| Comando o consulta ejecutada | Filtro con `TO_CHAR` vs rango `DATE` en PostgreSQL; `$expr` con `$year`/`$month` vs rango `ISODate` y proyección en MongoDB; `OFFSET`/`skip` vs keyset |
| Resultado antes | PostgreSQL tardó 16.698 ms con `TO_CHAR` (estimó mal 125 vs 1,139 reales); MongoDB tardó 44 ms con `$expr`; `OFFSET 40000` tardó 11.087 ms |
| Cambio aplicado | Reescritura a rango semiabierto de fechas, proyección de 2 o 3 campos, `ANALYZE ventas` y paginación por clave (`id > 40000`) |
| Resultado después | PostgreSQL bajó a 3.908 ms (4.547 ms tras `ANALYZE`, estimación corregida a 1,077 vs 1,139); MongoDB bajó a 32 ms; paginación keyset cayó a 0.065 ms en PG y 0 ms en MongoDB |
| Interpretación y conclusión | Quitar funciones sobre columnas y reducir campos proyectados recorta CPU y tráfico, pero sin índices todavía ocurre `Seq Scan`/`COLLSCAN`; paginar por clave elimina casi todo el costo |
| Evidencia (archivo) | evidencias/salidas/lab-4.2-pg.txt, evidencias/salidas/lab-4.2-mongo.txt y captura 03 |

## 1. Comparativa antes y después de reescribir consultas

| Motor | Variante probada | Plan utilizado | Filas o docs examinados | Devueltos | Tiempo planeación / ejecución |
| :--- | :--- | :--- | :--- | :--- | :--- |
| PostgreSQL | Sin optimizar (`TO_CHAR` + `SELECT *`) | `Seq Scan on ventas` | 50,000 (`shared hit=422`) | 1,139 (estimó 125) | 4.214 ms / 16.698 ms |
| PostgreSQL | Reescrita (rango + 3 columnas) antes de `ANALYZE` | `Seq Scan on ventas` | 50,000 (`shared hit=422`) | 1,139 (estimó 1,074) | 0.175 ms / 3.908 ms |
| PostgreSQL | Reescrita después de `ANALYZE ventas` | `Seq Scan on ventas` | 50,000 (`shared hit=422`) | 1,139 (estimó 1,077) | 0.122 ms / 4.547 ms |
| MongoDB | Sin optimizar (`$expr` + documento completo) | `COLLSCAN` | 50,000 | 1,550 | 44 ms |
| MongoDB | Reescrita (rango `ISODate` + proyección `{idcliente:1, importe:1, _id:0}`) | `PROJECTION_SIMPLE` sobre `COLLSCAN` | 50,000 | 1,550 | 32 ms |

## 2. Actualización de estadísticas del optimizador

En PostgreSQL al correr `ANALYZE ventas;` y consultar `pg_stat_user_tables`:
* `n_live_tup = 50000`, `last_analyze = 2026-12-16 08:13:18.466911+00` (y `last_autoanalyze = 08:12:26.241944+00`).
* Con `TO_CHAR`, el planificador no conocía la selectividad real de la expresión y subestimó 125 filas contra 1,139 reales. Al reescribir a `fecha_venta >= DATE '2026-01-01' AND fecha_venta < DATE '2026-02-01'`, el optimizador pudo usar los histogramas de `fecha_venta` y estimó 1,077 filas, muy cerca de las 1,139 reales.

En MongoDB, `db.Ventas.stats()` reportó `count: 50000`, `avgObjSize: 107` bytes, `size: 5,394,994` bytes, `storageSize: 1,826,816` bytes, `nindexes: 1` y `totalIndexSize: 536,576` bytes.

## 3. Paginación sobre volúmenes grandes (`OFFSET`/`skip` vs clave)

| Motor | Técnica de paginación | Claves o filas recorridas | Tiempo | Buffers o etapas |
| :--- | :--- | :--- | :--- | :--- |
| PostgreSQL | `ORDER BY id OFFSET 40000 LIMIT 100` | Recorrió 40,100 filas para devolver 100 | 11.087 ms | `Index Scan` con `shared hit=451` |
| PostgreSQL | `WHERE id > 40000 ORDER BY id LIMIT 100` | Leyó solo 100 filas directas | 0.065 ms | `Index Scan` con `shared hit=4` |
| MongoDB | `.sort({_id:1}).skip(40000).limit(100)` | Examinó 40,100 claves y 100 docs | 18 ms | Descarta 40,000 entradas del índice |
| MongoDB | `find({_id:{$gt:40000}}).sort({_id:1}).limit(100)` | Examinó 100 claves y 100 docs | 0 ms | Salto directo por B-Tree `_id_` |

## 4. Explicación

Aunque reescribir `TO_CHAR(...)` y `$expr` bajó el tiempo de CPU en la evaluación de filtros (de 16.698 ms a 3.908 ms en PostgreSQL y de 44 ms a 32 ms en MongoDB), ambos motores siguieron haciendo escaneo completo (`Seq Scan` / `COLLSCAN`) sobre las 50,000 ventas porque todavía no existen índices en `fecha_venta` ni en `estado`. Además, en consultas paginadas, cambiar `OFFSET 40000` / `skip(40000)` por filtrado por clave primaria (`id > 40000`) evitó recorrer 40,000 filas inutilizadas y redujo la lectura de 451 a 4 bloques en PostgreSQL.

## 5. Captura de consola

![Comparativa de paginación OFFSET vs clave en PostgreSQL](capturas/03-lab42-estadisticas-paginacion.png)
