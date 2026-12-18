# Laboratorio 4.6: Monitoreo, tablero y diagnóstico de incidente

Integrante: Javier Esaú Zaragoza Cervantes (@JavierEsau8001)
Scripts: scripts/lab-4.6/metricas_pg.sql, scripts/lab-4.6/incidente_pg.sh, scripts/lab-4.6/metricas_mongo.js, scripts/lab-4.6/analisis_mongo.js y scripts/lab-4.6/incidente_mongo.sh
Salidas crudas: evidencias/salidas/lab-4.6-pg.txt y evidencias/salidas/lab-4.6-mongo.txt

## Ficha de práctica

| Elemento | Registro del estudiante |
| :--- | :--- |
| Motor y versión | PostgreSQL 16.15 y MongoDB 7.0.43 Community |
| Fecha / equipo | 2026-12-17 / contenedores Docker `dba-u4-pg` y `dba-u4-mongo` |
| Objetivo de la prueba | Recolectar métricas de ambos motores, validar integridad, proponer un tablero con alertas y diagnosticar un incidente de consulta lenta |
| Comando o consulta ejecutada | `pg_stat_activity`, `pg_stat_database`, `VACUUM (VERBOSE, ANALYZE) ventas;`, `db.serverStatus()`, `db.runCommand({ validate: "Ventas" })`, `$currentOp` y `explain("executionStats")` |
| Resultado antes | Una consulta lenta activa en cada motor sin que nadie la hubiera detectado |
| Cambio aplicado | Se canceló con `pg_cancel_backend` en PostgreSQL y con `killOp` en MongoDB; en MongoDB además se probó un índice temporal y se eliminó |
| Resultado después | Sin sesiones lentas activas; el filtro de MongoDB pasó de 50,000 documentos examinados en 14 ms a 668 en 2 ms con el índice temporal |
| Interpretación y conclusión | Con las vistas de actividad se detecta, se mide y se mitiga una consulta lenta sin reiniciar el motor; el tablero y las alertas propuestas cubren los síntomas observados |
| Evidencia (archivo) | evidencias/salidas/lab-4.6-pg.txt, evidencias/salidas/lab-4.6-mongo.txt y captura 07 |

## 1. Métricas reales recolectadas

| Métrica | PostgreSQL 16.15 | MongoDB 7.0.43 |
| :--- | :--- | :--- |
| Tamaño de la base | 13 MB (tabla `ventas` con índices 5,304 kB) | dataSize 5,394,994 bytes, storageSize 1,826,816 bytes, indexSize 1,425,408 bytes |
| Conexiones | 1 sesión activa de 100 posibles (`max_connections`) | 4 actuales y 96,956 disponibles |
| Operaciones | 21 commits, 4 rollbacks, 6 filas actualizadas | 50,002 inserciones, 106 consultas, 200 actualizaciones, 272 comandos |
| Caché | 100.00 % de aciertos en `pg_stat_database` | 15,446,179 bytes en caché de 3,434,086,400 configurados |
| Bloqueos | 1 deadlock acumulado (el del Lab 4.5) | No aplica |
| Índices en `ventas` | `idx_ventas_cliente` 392 kB, `idx_ventas_estado_fecha` 392 kB y `ventas_pkey` 1,112 kB | 3 índices: `_id_`, `idx_ventas_cliente` e `idx_ventas_estado_fecha` |

Las estadísticas de PostgreSQL se reiniciaron con `pg_stat_reset()` durante las pruebas del Lab 4.5, por eso los contadores son bajos y `n_live_tup` empezó en 0 antes del `VACUUM`.

## 2. Validación de integridad

PostgreSQL: `VACUUM (VERBOSE, ANALYZE) ventas;` recorrió 3 de 422 páginas, eliminó 8 tuplas muertas y dejó 50,000 filas vivas. Después `pg_stat_user_tables` mostró `n_live_tup = 50000`, `n_dead_tup = 4` y fecha de `last_vacuum` y `last_analyze` actualizadas.

MongoDB: `db.runCommand({ validate: "Ventas" })` devolvió `valid: true`, `nrecords: 50000`, `nIndexes: 3`, sin errores ni advertencias.

DBCC y DMV: `DBCC CHECKDB` y las vistas de administración dinámica (DMV) pertenecen a Microsoft SQL Server. No existen con ese nombre en PostgreSQL ni en MongoDB. Sus equivalentes aquí son `VACUUM`, `ANALYZE` y las vistas `pg_stat_*` en PostgreSQL, y `validate`, `serverStatus` y `$currentOp` en MongoDB.

## 3. Tablero propuesto

| Indicador | Unidad | Fuente |
| :--- | :--- | :--- |
| Conexiones activas frente al máximo | sesiones y porcentaje | `pg_stat_activity` y `serverStatus().connections` |
| Duración de la consulta más lenta activa | segundos | `now() - query_start` y `$currentOp.secs_running` |
| Aciertos de caché | porcentaje | `blks_hit` y `blks_read` de `pg_stat_database`; caché de WiredTiger |
| Tuplas muertas de `ventas` | filas | `n_dead_tup` de `pg_stat_user_tables` |
| Espacio libre en disco | porcentaje | sistema operativo del host |
| Operaciones por segundo | operaciones/s | `xact_commit` y `opcounters` |
| Deadlocks y esperas por lock | eventos | `pg_stat_database.deadlocks` y `wait_event_type = 'Lock'` |

## 4. Alertas propuestas

| Alerta | Umbral | Duración | Severidad | Acción |
| :--- | :--- | :--- | :--- | :--- |
| Consulta lenta | Consulta activa por más de 5 s | 1 minuto seguido | Media | Revisar con `EXPLAIN (ANALYZE, BUFFERS)` o `explain`, cancelar con `pg_cancel_backend` o `killOp` si bloquea |
| Conexiones altas | Más del 80 % de `max_connections` | 5 minutos | Alta | Revisar quién abre sesiones, aplicar pool de conexiones |
| Espacio en disco bajo | Menos del 15 % libre | 10 minutos | Crítica | Liberar espacio o ampliar disco; pausar respaldos grandes |

## 5. Reporte del incidente simulado (ítems 25 a 30)

Escenario: durante el laboratorio, una consulta lenta ocupa un proceso de cada motor y alguien reporta que el sistema responde lento.

PostgreSQL

| Paso | Qué se hizo | Resultado |
| :--- | :--- | :--- |
| 25. Definir impacto y alcance | Se simuló una carga lenta activa en segundo plano (`SELECT count(*), pg_sleep(8) FROM ventas a CROSS JOIN (...)`) | Sesión lenta en curso afectando concurrencia |
| 26. Comprobar disponibilidad y recursos | `pg_stat_activity` con `now() - query_start` y estado del motor | pid 172, `state = active`, `wait_event = PgSleep`, duración 00:00:01.968925 |
| 27. Identificar sesiones o consultas anómalas y esperas | Revisión de `pg_stat_activity` y conteo de `wait_event_type = 'Lock'` | 0 esperas por lock; la sesión lenta espera en `PgSleep` |
| 28. Revisar cambios recientes | Confirmación de índices vigentes antes de analizar | Sin cambios recientes de esquema o índices |
| 29. Reproducir en entorno controlado y comparar planes | `EXPLAIN (ANALYZE, BUFFERS)` de la consulta | `Index Only Scan using idx_ventas_estado_fecha`, 13.949 ms de ejecución, `shared hit=99`; la lentitud venía de `pg_sleep`, no del acceso a datos |
| 30. Aplicar mitigación segura, validar y documentar causa raíz | `pg_cancel_backend(pid)` y conteo final de sesiones lentas activas | `cancelada = t`, la sesión recibió `canceling statement due to user request`, 0 sesiones lentas activas |

MongoDB

| Paso | Qué se hizo | Resultado |
| :--- | :--- | :--- |
| 25. Definir impacto y alcance | Se lanzó un `find` con `$where` y `sleep(200)` en segundo plano | Operación lenta activa consumiendo tiempo de respuesta |
| 26. Comprobar disponibilidad y recursos | Revisión de operaciones activas con `$currentOp` sobre `BDventas.Ventas` | opid 3780, `op: query`, `secs_running: 2` |
| 27. Identificar sesiones o consultas anómalas y esperas | Inspección de filtros y bloqueos en `currentOp` | `planSummary: COLLSCAN`, sin esperas por lock |
| 28. Revisar cambios recientes | Verificación de índices existentes en `Ventas` | Solo `_id_`, `idx_ventas_cliente` e `idx_ventas_estado_fecha` |
| 29. Reproducir en entorno controlado y comparar planes | `explain("executionStats")` por `ciudad` e `importe` sin índice vs con índice temporal `{ ciudad: 1, importe: 1 }` | Pasó de `COLLSCAN` con 50,000 docs examinados en 14 ms a 668 docs y 668 claves en 2 ms |
| 30. Aplicar mitigación segura, validar y documentar causa raíz | `killOp(3780)`, eliminación del índice temporal y `getIndexes()` | `ok: 1`, sesión interrumpida y colección limpia con los 3 índices originales |

Causa raíz: consultas sin índice o con funciones que obligan a recorrer toda la colección o a esperar. Acción preventiva: crear el índice compuesto solo si la consulta es frecuente, ya que el Lab 4.3 mostró su costo de escritura, y agregar la alerta de consulta lenta.

## 6. Captura de consola

La captura se tomó en una corrida posterior de verificación, por lo que el porcentaje de caché en PostgreSQL (88.53 %) y las 5 tuplas muertas reportadas varían respecto a la tabla inicial.

![Métricas activas, VACUUM y validate](capturas/07-lab46-monitoreo.png)
