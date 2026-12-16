# Laboratorio 4.4: Diseño documental y agregaciones en MongoDB

Integrante: Genaro Isaac Cárdenas Soto (@darksitoV)
Script: scripts/lab-4.4/nosql_agregaciones_mongo.js
Salida cruda: evidencias/salidas/lab-4.4-mongo.txt

## Ficha de práctica

| Elemento | Registro del estudiante |
| :--- | :--- |
| Motor y versión | MongoDB 7.0.43 Community (`BDventas.Ventas`, 50,000 documentos) |
| Fecha / equipo | 2026-12-16 / Contenedor Podman `dba-u4-mongo` |
| Objetivo de la prueba | Probar consultas filtradas/ordenadas con índice compuesto, implementar un pipeline de agregación de ventas por cliente y comparar diseño referenciado vs desnormalizado |
| Comando o consulta ejecutada | `db.Ventas.find({estado:"Pagada"}).sort({fecha_venta:-1}).limit(10)`, `aggregate` top 10 clientes y comparativa `ventas_ref` (`$lookup`) vs `ventas_emb` |
| Resultado antes | Sin índice compuesto alineado una consulta ordenada recorre la colección y ordena en memoria |
| Cambio aplicado | Ejecución aprovechando `idx_ventas_estado_fecha` (`{estado:1, fecha_venta:-1}`), pipeline de agrupación y prueba de ambos modelos documentales |
| Resultado después | La consulta ordenada examinó solo 10 claves en 0 ms sin etapa `SORT`; el pipeline usó `IXSCAN` sobre 35,002 docs pagados en 100 ms |
| Interpretación y conclusión | Alinear el índice al filtro y orden elimina ordenamientos costosos; en diseño documental conviene referenciar datos cambiantes y embeber solo atributos históricos de la venta |
| Evidencia (archivo) | evidencias/salidas/lab-4.4-mongo.txt y captura 05 |

## 1. Consulta filtrada/ordenada con índice compuesto

Al correr `db.Ventas.find({estado:"Pagada"}).sort({fecha_venta:-1}).limit(10).explain("executionStats")`, el plan ganador fue `LIMIT -> FETCH -> IXSCAN` usando `idx_ventas_estado_fecha`: examinó únicamente 10 claves y 10 documentos en 0 ms. No aparece etapa `SORT` en memoria porque las entradas del índice ya vienen ordenadas por `fecha_venta` descendente dentro de `estado = "Pagada"`.

## 2. Pipeline de ventas agrupadas por cliente

Se ejecutó la agregación `$match ({estado: "Pagada"}) -> $group (_id: "$idcliente", totalVentas, operaciones) -> $sort ({totalVentas: -1}) -> $limit (10)`:
* Plan de acceso: utilizó `IXSCAN` sobre `idx_ventas_estado_fecha` seguido de `PROJECTION_SIMPLE` (proyectando únicamente `idcliente` e `importe`), recorriendo los 35,002 documentos pagados en 100 ms (estimación de etapa 84 ms).
* Primeros resultados observados: `idcliente = 81` lideró con 164,180 en 20 operaciones, seguido de `2491` (163,360 en 20 ops) y `2051` (162,960 en 20 ops).

## 3. Comparativa de diseño: referenciado vs desnormalizado

Se compararon dos colecciones de prueba: `ventas_ref` + `clientes_ref` (modelo referenciado consultado con `$lookup`) frente a `ventas_emb` (modelo desnormalizado con el subdocumento `cliente` incrustado en cada venta).

| Aspecto | Modelo referenciado (`ventas_ref` + `clientes_ref`) | Modelo desnormalizado (`ventas_emb`) |
| :--- | :--- | :--- |
| Lectura de venta con datos del cliente | Requiere `$lookup` entre colecciones (cruce adicional) | Un solo `findOne` entrega venta, nombre y ciudad en una lectura |
| Cambio de datos del cliente (correo o ciudad) | Un único `updateOne` en `clientes_ref` mantiene consistencia | Exige actualizar todas las ventas históricas o tolerar datos desactualizados |
| Tamaño del documento | Compacto; no duplica datos del cliente en cada venta | Crece por la repetición de atributos en cada documento |

Decisión de diseño: para `BDventas` conviene un esquema híbrido. Se mantiene la referencia `idcliente` hacia el maestro de clientes para evitar inconsistencias cuando cambian teléfonos o correos, e incrustar dentro de la venta únicamente los datos que describen el momento histórico de la operación (como la ciudad o sucursal donde se vendió).

## 4. Captura de consola

![Agregación top 5 clientes pagados y plan con índice compuesto en MongoDB](capturas/05-lab44-agregacion-mongo.png)
