# Informe del Proyecto Integrador: DBA de una tienda (Unidad IV)

Equipo de trabajo:
* Integrante 1 (Entorno, Labs 4.1 a 4.4): Genaro Isaac Cárdenas Soto (@darksitoV)
* Integrante 2 (Labs 4.5 a 4.7 y cierre): Javier Esaú Zaragoza Cervantes (@JavierEsau8001)

Escenario: Administración, optimización y monitoreo de `bdventas` (PostgreSQL 16.15) y `BDventas` (MongoDB 7.0.43 Community) con 50,000 ventas del periodo 2025-01-01 al 2026-11-30.

## 41. Preparación de datos de prueba, versiones y configuración

Se levantaron contenedores independientes con las mismas imágenes oficiales (`postgres:16` y `mongo:7`), en Podman para los laboratorios 4.1 a 4.4 y en Docker para los laboratorios 4.5 a 4.7:
* PostgreSQL 16.15 (Debian 16.15-1.pgdg13+2): base `bdventas`, tabla `ventas` con 50,000 filas (25,079 en `Pagada` y 24,921 en `Pendiente`), tamaño total de base 12 MB, tabla 4,520 kB, `shared_buffers = 128MB`, `work_mem = 4MB`, `effective_cache_size = 4GB`. Script: scripts/setup/01_crear_bdventas_pg.sql.
* MongoDB 7.0.43 Community: base `BDventas`, colección `Ventas` con validador `$jsonSchema` en modo estricto y 50,000 documentos (35,002 en `Pagada` y 14,998 en `Pendiente`), `dataSize = 5,394,994` bytes, `storageSize = 1,826,816` bytes con WiredTiger (3.43 GB máximo de caché configurado). Script: scripts/setup/02_crea_BDventas_mongo.js.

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

## 46. Situación de concurrencia y resolución

En el Lab 4.5 (evidencias/lab-4.5-concurrencia.md) se probó el bloqueo entre dos sesiones en PostgreSQL. La sesión 1 actualizó la fila 1 sin confirmar y la sesión 2 quedó en espera con `wait_event_type = Lock` y `wait_event = transactionid` durante 2.008 s al momento de consultar `pg_stat_activity`. Al hacer `ROLLBACK` en la sesión 1, la sesión 2 se desbloqueó tras 4,034.502 ms en total. Con orden inverso sobre las filas 1 y 2, PostgreSQL detectó el ciclo y devolvió `ERROR: deadlock detected`, abortó una sesión y `pg_stat_database` registró `deadlocks = 1`. Todas las pruebas se revirtieron y las filas quedaron en 9992.30 y 4422.11.

En MongoDB, dos clientes ejecutaron 50 decrementos cada uno con `$inc` sobre `inventario_demo` y el stock final fue exactamente 0. Con el contraste de leer y escribir con `$set`, el stock final fue 44 en vez de 0, es decir, se perdieron 44 decrementos. La resolución recomendada es usar operaciones atómicas por documento en MongoDB y, en PostgreSQL, actualizar siempre en el mismo orden y con transacciones cortas.

## 47. Propuesta de monitoreo, alertas y tablero

En el Lab 4.6 (evidencias/lab-4.6-monitoreo.md) se recolectaron métricas reales: PostgreSQL con 13 MB de base, 1 sesión activa de 100 posibles y 100.00 % de aciertos de caché; MongoDB con dataSize de 5,394,994 bytes, indexSize de 1,425,408 bytes con 3 índices y 4 conexiones actuales. El tablero propuesto tiene 7 indicadores con unidad y fuente (conexiones, duración de consulta más lenta, aciertos de caché, tuplas muertas, espacio libre, operaciones por segundo y deadlocks) y 3 alertas: consulta activa por más de 5 s, conexiones por encima del 80 % y espacio libre por debajo del 15 %.

El incidente simulado se resolvió en 6 pasos. En PostgreSQL se detectó una sesión activa de 1.97 s en `pg_stat_activity`, no había esperas por lock, el plan mostró `Index Only Scan` en 13.949 ms y se canceló con `pg_cancel_backend`. En MongoDB se vio la operación en `$currentOp` con `COLLSCAN`, se midieron 50,000 documentos examinados para devolver 668 en 14 ms y con un índice temporal bajó a 668 documentos y 2 ms; la operación se canceló con `killOp`. La integridad quedó validada: `VACUUM (VERBOSE, ANALYZE) ventas;` dejó 50,000 filas vivas y `validate` devolvió `valid: true` con 50,000 registros. DBCC y DMV son de SQL Server y no existen con ese nombre en estos motores.

## 48. Automatización de respaldo y restauración de prueba

En el Lab 4.7 (evidencias/lab-4.7-automatizacion.md) el script scripts/lab-4.7/respaldo_restore.ps1 ejecutó `pg_dump -Fc` en 0.51 s (651,219 bytes) y `mongodump` en 0.32 s (5,400,432 bytes), ambos con código de salida 0. La restauración en `bdventas_restore` con `pg_restore` tardó 0.52 s y recuperó 50,000 filas; `mongorestore` en `BDventas_restore` tardó 1.50 s y recuperó 50,000 documentos con sus índices. Antes de respaldar, el script mide el espacio libre (16.42 % en la ejecución, con umbral de 15 %) y si algún comando falla o el espacio es menor al umbral termina con código distinto de 0 para disparar la alerta. Las credenciales se toman de variables de entorno y nunca del código. Al final se eliminan las bases de prueba y los archivos de respaldo.

## 49. Conclusiones conjuntas y evidencias finales

Con 50,000 ventas en cada motor se comprobó que los índices bien elegidos reducen mucho la lectura (de 5.954 ms a 0.090 ms en PostgreSQL por cliente) aunque aumentan el costo de escritura, que la concurrencia se controla con transacciones cortas y operaciones atómicas, que el monitoreo con las vistas del propio motor permite detectar y mitigar una consulta lenta sin reiniciar, y que un respaldo solo es confiable si se prueba su restauración. PostgreSQL ofrece integridad transaccional fuerte y MongoDB ofrece flexibilidad de esquema con atomicidad por documento. Para esta tienda conviene mantener PostgreSQL para ventas y usar MongoDB donde se necesiten documentos flexibles, con índices mínimos, alertas operativas y respaldos automáticos verificados.

Evidencias gráficas incluidas (evidencias/capturas/):
* 01-setup-50000-registros.png
* 02-lab41-metricas-pg-mongo.png
* 03-lab42-estadisticas-paginacion.png
* 04-lab43-indices-planes.png
* 05-lab44-agregacion-mongo.png
* 06-lab45-bloqueo-deadlock.png
* 07-lab46-monitoreo.png
* 08-lab47-respaldo-restore.png