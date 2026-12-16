# Informe del Proyecto Integrador: DBA de una tienda (Unidad IV)

Equipo de trabajo:
* Integrante 1 (Entorno, Labs 4.1 a 4.4): Genaro Isaac Cárdenas Soto (@darksitoV)
* Integrante 2 (Labs 4.5 a 4.7 y cierre): [Pendiente: Nombre completo y usuario GitHub del compañero]

Escenario: Administración, optimización y monitoreo de `bdventas` (PostgreSQL 16.15) y `BDventas` (MongoDB 7.0.43 Community) con 50,000 ventas del periodo 2025-01-01 al 2026-11-30.

## 41. Preparación de datos de prueba, versiones y configuración

Se levantaron dos contenedores aislados en Podman (`dba-u4-pg` con `postgres:16` y `dba-u4-mongo` con `mongo:7`):
* PostgreSQL 16.15 (Debian 16.15-1.pgdg13+2): base `bdventas`, tabla `ventas` con 50,000 filas (25,079 en `Pagada` y 24,921 en `Pendiente`), tamaño total de base 12 MB, tabla 4,520 kB, `shared_buffers = 128MB`, `work_mem = 4MB`, `effective_cache_size = 4GB`. Script: scripts/setup/01_crear_bdventas_pg.sql.
* MongoDB 7.0.43 Community: base `BDventas`, colección `Ventas` con validador `$jsonSchema` en modo estricto y 50,000 documentos (35,002 en `Pagada` y 14,998 en `Pendiente`), `dataSize = 5,394,994` bytes, `storageSize = 1,826,816` bytes con WiredTiger (`3.43` GB máximo de caché configurado). Script: scripts/setup/02_crea_BDventas_mongo.js.

## 42. Línea base de consultas representativas

Sin índices secundarios activos (Lab 4.1, evidencias/lab-4.1-diagnostico.md):
* PostgreSQL (`WHERE idcliente = 101`): `Seq Scan on ventas`, 49,968 filas descartadas, 32 devueltas, `shared hit=422`, 0.404 ms planeación y 3.521 ms ejecución; throughput en muestra de 2.018 s: 4.46 transacciones por segundo.
* MongoDB (`{idcliente: 101}`): `COLLSCAN`, 50,000 documentos examinados, 20 devueltos, 0 claves examinadas, 29 ms; throughput en 2.28 s: 4.39 consultas por segundo.

## 43. Detección de consulta costosa y optimización

En el Lab 4.2 (evidencias/lab-4.2-optimizacion.md) se comparó una búsqueda mensual de ventas pagadas con funciones sobre `fecha_venta` frente a rango directo, proyección acotada y actualización de estadísticas (`ANALYZE ventas;`):
* PostgreSQL: cambió de `TO_CHAR(fecha_venta, 'YYYY-MM') = '2026-01'` con `SELECT *` (16.698 ms y estimación errónea de 125 vs 1,139 filas) a rango directo con 3 columnas (3.908 ms antes y 4.547 ms después de `ANALYZE`, estimación corregida a 1,077 filas). En paginación profunda, cambiar `OFFSET 40000` (11.087 ms, 451 buffers) por `WHERE id > 40000` cayó a 0.065 ms (4 buffers).
* MongoDB: cambió de `$expr` con `$year`/`$month` (44 ms, 50,000 docs examinados) a rango `ISODate` más proyección `{idcliente:1, importe:1, _id:0}` (32 ms). En paginación, `skip(40000)` bajó de 18 ms (40,100 claves) a 0 ms con `_id: {$gt: 40000}` (100 claves).

## 44. Diseño de índices y costo de escritura

En el Lab 4.3 (evidencias/lab-4.3-indices.md) se crearon dos índices secundarios justificados en ambos motores: `idx_ventas_cliente` (`idcliente`) e `idx_ventas_estado_fecha` (`estado, fecha_venta` en PG; `{estado:1, fecha_venta:-1}` en MongoDB).
* Mejora de lectura: búsqueda por cliente bajó de 5.954 ms a 0.090 ms en PostgreSQL (98.5 % menos) y de 26 ms a 2 ms en MongoDB; búsqueda por estado y mes bajó de 3.320 ms a 1.081 ms en PostgreSQL y de 25 ms a 6 ms en MongoDB.
* Costo de escritura (inserción de 2,000 registros): en PostgreSQL subió de 17.421 ms (solo PK, 1,152 kB) a 22.369 ms con 2 índices (1,936 kB) y a 31.748 ms con 5 índices (3,912 kB); en MongoDB pasó de 51 ms (solo `_id_`, 552 KB) a 53 ms con 2 índices (1.39 MB) y 65 ms con 5 índices (3.04 MB). Por ese costo se descartaron índices sobre `ciudad`, `importe` y `estado` por separado.

## 45. Agregación MongoDB y justificación del esquema documental

En el Lab 4.4 (evidencias/lab-4.4-nosql-agregaciones.md) la consulta ordenada de ventas pagadas recientes aprovechó `idx_ventas_estado_fecha` en 0 ms examinando solo 10 claves sin ordenar en RAM. El pipeline `$match -> $group -> $sort -> $limit` calculó el top 10 de clientes pagados usando `IXSCAN` sobre 35,002 documentos en 100 ms (mayor cliente `idcliente = 81` con 164,180 en 20 operaciones). Se comparó además diseño referenciado (`$lookup`) vs desnormalizado embebido, recomendando un esquema híbrido: referenciar datos maestros cambiantes del cliente y embeber solo atributos del evento de venta.

## 46. Situación de concurrencia y resolución (Pendiente - Integrante 2)

Espacio reservado para documentar las pruebas del Lab 4.5: bloqueo entre dos sesiones en PostgreSQL con `pg_stat_activity`, deadlock controlado en laboratorio con orden inverso y actualización atómica `$inc` concurrente en MongoDB.

## 47. Propuesta de monitoreo, alertas y tablero (Pendiente - Integrante 2)

Espacio reservado para integrar las métricas recolectadas en ambos motores, el tablero de al menos seis indicadores con unidades, las tres alertas operativas, el reporte de incidente simulado y la validación de integridad (`VACUUM` / `validate`) del Lab 4.6.

## 48. Automatización de respaldo y restauración de prueba (Pendiente - Integrante 2)

Espacio reservado para documentar los scripts automatizados de respaldo (`pg_dump -Fc` y `mongodump`), la restauración verificada en bases de prueba (`pg_restore` y `mongorestore`), tiempos, tamaños, códigos de salida y alerta por fallo o espacio en disco del Lab 4.7.

## 49. Conclusiones conjuntas y evidencias finales (Pendiente - Integrante 2)

Espacio reservado para las conclusiones finales del equipo tras completar las prácticas 4.1 a 4.7.

Evidencias gráficas incluidas hasta este avance (evidencias/capturas/):
* 01-setup-50000-registros.png
* 02-lab41-metricas-pg-mongo.png
* 03-lab42-estadisticas-paginacion.png
* 04-lab43-indices-planes.png
* 05-lab44-agregacion-mongo.png
