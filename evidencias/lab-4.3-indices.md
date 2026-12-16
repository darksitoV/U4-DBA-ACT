# Laboratorio 4.3: Diseño y evaluación de índices

Integrante: Genaro Isaac Cárdenas Soto (@darksitoV)
Scripts: scripts/lab-4.3/indices_pg.sql y scripts/lab-4.3/indices_mongo.js
Salidas crudas: evidencias/salidas/lab-4.3-pg.txt y evidencias/salidas/lab-4.3-mongo.txt

## Ficha de práctica

| Elemento | Registro del estudiante |
| :--- | :--- |
| Motor y versión | PostgreSQL 16.15 y MongoDB 7.0.43 Community |
| Fecha / equipo | 2026-12-16 / Contenedores Podman `dba-u4-pg` y `dba-u4-mongo` (50,000 ventas) |
| Objetivo de la prueba | Medir ganancia en lecturas con un índice simple y uno compuesto y cuantificar el costo en escrituras y almacenamiento |
| Comando o consulta ejecutada | `CREATE INDEX idx_ventas_cliente`, `CREATE INDEX idx_ventas_estado_fecha`, equivalentes en MongoDB e inserción de 2,000 registros por escenario |
| Resultado antes | Búsqueda por cliente: 5.954 ms (PG) y 26 ms (MongoDB); por estado y fecha: 3.320 ms (PG) y 25 ms (MongoDB); inserción 2,000 filas: 17.421 ms (PG) y 51 ms (MongoDB) |
| Cambio aplicado | Creación de `idx_ventas_cliente` y `idx_ventas_estado_fecha`, prueba de carga con 3 índices adicionales y limpieza final dejando solo los recomendados |
| Resultado después | Lectura por cliente bajó a 0.090 ms (PG) y 2 ms (MongoDB); estado+fecha bajó a 1.081 ms (PG) y 6 ms (MongoDB); inserción con 5 índices subió a 31.748 ms en PG y 65 ms en MongoDB |
| Interpretación y conclusión | Dos índices selectivos aceleran las consultas clave reduciendo bloques y documentos examinados; crear índices de más duplica el tamaño de índices y frena las inserciones |
| Evidencia (archivo) | evidencias/salidas/lab-4.3-pg.txt, evidencias/salidas/lab-4.3-mongo.txt y captura 04 |

## 1. Impacto en consultas (antes vs después)

| Motor | Consulta | Antes (sin índice secundario) | Después (con índices) | Mejora medida |
| :--- | :--- | :--- | :--- | :--- |
| PostgreSQL | Por cliente (`idcliente = 101`, 32 filas) | `Seq Scan`, 5.954 ms, `shared hit=472` | `Bitmap Index Scan` en `idx_ventas_cliente`, 0.090 ms, 32 buffers | 98.5 % menos tiempo |
| PostgreSQL | Por estado `Pagada` y enero 2026 (1,139 filas) | `Seq Scan`, 3.320 ms, `shared hit=472` | `Bitmap Index Scan` en `idx_ventas_estado_fecha`, 1.081 ms, 392 buffers | 67.4 % menos tiempo |
| MongoDB | Por cliente (`idcliente: 101`, 20 docs) | `COLLSCAN`, 50,000 docs examinados, 26 ms | `IXSCAN` en `idx_ventas_cliente`, 20 keys y 20 docs, 2 ms | 92.3 % menos tiempo |
| MongoDB | Por estado `Pagada` y enero 2026 (1,550 docs) | `COLLSCAN`, 50,000 docs examinados, 25 ms | `IXSCAN` en `idx_ventas_estado_fecha`, 1,550 keys y 1,550 docs, 6 ms | 76.0 % menos tiempo |

## 2. Costo de escritura y tamaño al insertar 2,000 registros

| Escenario de índices | PostgreSQL: tamaño de índices | PostgreSQL: `INSERT` 2,000 filas | MongoDB: `totalIndexSize` | MongoDB: `insertMany` 2,000 docs |
| :--- | :--- | :--- | :--- | :--- |
| Solo clave primaria (`ventas_pkey` / `_id_`) | 1152 kB | 17.421 ms | 565,248 B (552 KB) | 51 ms |
| Conjunto recomendado (PK + 2 índices) | 1936 kB | 22.369 ms (+28.4 %) | 1,454,080 B (1.39 MB) | 53 ms (+3.9 %) |
| Sobrecargado (PK + 5 índices) | 3912 kB | 31.748 ms (+82.2 %) | 3,182,592 B (3.04 MB) | 65 ms (+27.5 %) |

Al concluir las mediciones se eliminaron los 3 índices temporales (`idx_tmp_ciudad`, `idx_tmp_importe`, `idx_tmp_fecha`) y los 2,000 registros sintéticos de prueba, conservando `ventas` y `Ventas` exactamente con 50,000 registros.

## 3. Conjunto mínimo propuesto y cuáles no crear

Conjunto mínimo recomendado (activo en ambos motores):
1. Clave primaria (`ventas_pkey` en `id` / `_id_` en `_id`): unicidad y paginación eficiente por rango.
2. `idx_ventas_cliente` sobre `idcliente`: alta selectividad (20 a 32 registros por cliente sobre 50,000).
3. `idx_ventas_estado_fecha` sobre `(estado, fecha_venta)` en PostgreSQL y `{estado: 1, fecha_venta: -1}` en MongoDB: resuelve filtros por estado y rango de fechas y evita ordenamientos en memoria sobre fechas recientes.

Índices que no crearía:
* Índice simple sobre `estado`: solo tiene 2 valores distintos (`Pagada` y `Pendiente`, entre 50 % y 70 % de los registros), por lo que es poco selectivo; además ya queda cubierto como prefijo por `idx_ventas_estado_fecha`.
* Índice simple sobre `ciudad`: distribuye de forma pareja en 5 ciudades (aproximadamente 10,000 ventas por ciudad, 20 % del total); casi siempre conviene evitar ese costo extra en escrituras y disco.
* Índice sobre `importe`: casi nunca se consulta por igualdad exacta en montos continuos y encarece inserciones y actualizaciones sin aportar valor claro.

## 4. Captura de consola

![Planes con índice simple y tamaños en PostgreSQL y MongoDB](capturas/04-lab43-indices-planes.png)
