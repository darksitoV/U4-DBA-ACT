# Laboratorio 4.5: Concurrencia controlada en PostgreSQL y MongoDB

Integrante: Javier Esaú Zaragoza Cervantes (@JavierEsau8001)
Scripts: scripts/lab-4.5/concurrencia_pg.sh, scripts/lab-4.5/concurrencia_mongo.sh, scripts/lab-4.5/inc_concurrente_mongo.js y scripts/lab-4.5/rmw_sin_inc_mongo.js
Salidas crudas: evidencias/salidas/lab-4.5-pg.txt y evidencias/salidas/lab-4.5-mongo.txt

## Ficha de práctica

| Elemento | Registro del estudiante |
| :--- | :--- |
| Motor y versión | PostgreSQL 16.15 (`bdventas.ventas`, 50,000 filas) y MongoDB 7.0.43 (`BDventas`, 50,000 documentos) |
| Fecha / equipo | 2026-12-17 / contenedores Docker `dba-u4-pg` y `dba-u4-mongo` |
| Objetivo de la prueba | Provocar un bloqueo entre dos sesiones, un deadlock controlado y comparar una actualización atómica `$inc` contra leer y luego escribir |
| Comando o consulta ejecutada | `UPDATE ventas ... WHERE id = 1` desde dos sesiones, `pg_stat_activity`, orden inverso sobre las filas 1 y 2, y 100 decrementos en paralelo sobre `inventario_demo` |
| Resultado antes | Fila 1 con importe 9992.30, fila 2 con 4422.11 y stock de prueba en 100 |
| Cambio aplicado | Todas las transacciones de PostgreSQL terminan en `ROLLBACK`; las colecciones temporales de MongoDB se eliminan al final |
| Resultado después | La sesión 2 esperó 4,034.502 ms por el bloqueo, PostgreSQL detectó el deadlock y abortó una transacción, y `$inc` dejó el stock exacto en 0 mientras la versión sin `$inc` terminó en 44 |
| Interpretación y conclusión | Un `UPDATE` sin confirmar bloquea la fila para otros escritores; el orden inverso crea un ciclo que PostgreSQL resuelve abortando una sesión; en MongoDB `$inc` es atómico por documento y evita perder actualizaciones |
| Evidencia (archivo) | evidencias/salidas/lab-4.5-pg.txt, evidencias/salidas/lab-4.5-mongo.txt y captura 06 |

## 1. Prueba A: bloqueo simple en PostgreSQL

La sesión 1 ejecutó `BEGIN; UPDATE ventas SET importe = importe + 10 WHERE id = 1; SELECT pg_sleep(5); ROLLBACK;`. Un segundo después, la sesión 2 intentó `UPDATE ventas SET importe = importe + 5 WHERE id = 1;` sobre la misma fila. Con una tercera sesión se consultó `pg_stat_activity` a los 2 segundos:

| pid | wait_event_type | wait_event | state | espera |
| :--- | :--- | :--- | :--- | :--- |
| 136 | Lock | transactionid | active | 00:00:02.008475 |

En `pg_locks` apareció un `ShareLock` de tipo `transactionid` con `granted = f` para el pid 136, que esperaba la transacción del pid 132 (dueña del `ExclusiveLock` concedido). Cuando la sesión 1 hizo `ROLLBACK`, la sesión 2 se desbloqueó y terminó su `UPDATE`; con `\timing` se midió 4,034.502 ms de espera total. La sesión 2 también se revirtió para no cambiar los datos.

## 2. Prueba B: deadlock controlado

La sesión 1 bloqueó el `id = 1`, esperó 2 segundos con `pg_sleep(2)` y luego intentó actualizar el `id = 2`. La sesión 2 hizo lo contrario: bloqueó el `id = 2`, esperó 2 segundos y luego intentó el `id = 1`. PostgreSQL detectó el ciclo y respondió con este error real:

```
ERROR:  deadlock detected
DETAIL:  Process 146 waits for ShareLock on transaction 753; blocked by process 145.
Process 145 waits for ShareLock on transaction 754; blocked by process 146.
HINT:  See server log for query details.
CONTEXT:  while updating tuple (421,19) in relation "ventas"
```

Una sesión fue abortada y la otra pudo terminar. `pg_stat_database` registró `deadlocks = 1`. Al final las filas 1 y 2 quedaron igual que al inicio (9992.30 y 4422.11), porque todo se hizo con `ROLLBACK`. Este deadlock se provocó solo en laboratorio. En producción se evita actualizando siempre las filas en el mismo orden y manteniendo las transacciones cortas.

## 3. Prueba MongoDB: actualización atómica con `$inc`

Se creó `inventario_demo` con un documento `{ _id: "prod-1", stock: 100 }`. Dos procesos `mongosh` en paralelo ejecutaron cada uno 50 veces `updateOne({ _id: "prod-1" }, { $inc: { stock: -1 } })`.

| Cliente | Actualizaciones aplicadas |
| :--- | :--- |
| A | 50 |
| B | 50 |

El stock final fue exactamente 0. Para contrastar, se repitió el experimento en `inventario_rmw` leyendo el documento con `findOne` y escribiendo `stock - 1` con `$set`. Ambos clientes terminaron sus 50 ciclos, pero el stock final fue 44 y no 0, porque varias lecturas vieron el mismo valor y una escritura pisó a la otra. Se perdieron 44 decrementos. Al terminar se eliminaron las dos colecciones temporales y `Ventas` conservó sus 50,000 documentos.

## 4. Niveles de aislamiento

| Nivel | PostgreSQL | MongoDB |
| :--- | :--- | :--- |
| Read Uncommitted | Se comporta como Read Committed, no permite lecturas sucias | No existe como tal; el read concern `local` o `available` lee lo que ve el nodo |
| Read Committed | Valor por defecto; cada sentencia ve solo datos confirmados al empezar la sentencia (MVCC) | Read concern `majority` devuelve datos confirmados por la mayoría |
| Repeatable Read | Toda la transacción ve la misma foto de los datos | Transacciones multidocumento con read concern `snapshot` |
| Serializable | Detecta conflictos con SSI y puede abortar con error de serialización | No hay equivalente directo; se logra con transacciones y write concern `majority` |

Lecturas anómalas permitidas por cada nivel en PostgreSQL:

| Nivel | Lectura sucia | Lectura no repetible | Lectura fantasma |
| :--- | :--- | :--- | :--- |
| Read Uncommitted | No | Sí | Sí |
| Read Committed | No | Sí | Sí |
| Repeatable Read | No | No | No |
| Serializable | No | No | No |

En PostgreSQL el MVCC permite que las lecturas no bloqueen a las escrituras. Lo que sí se bloquea es un escritor contra otro escritor sobre la misma fila, que es lo que mostró la prueba A. En MongoDB la atomicidad está a nivel de documento, por eso un solo `$inc` es seguro aunque haya muchos clientes.

## 5. Captura de consola

La captura se tomó repitiendo las pruebas. Como las sesiones corren en paralelo, los números de proceso, las esperas y el stock sin `$inc` cambian de una corrida a otra (en la captura salió 48 y en la salida guardada 44), pero el comportamiento es el mismo: espera por lock, deadlock detectado, stock 0 con `$inc` y stock distinto de 0 sin `$inc`.

![Bloqueo, deadlock y resultado de inc en MongoDB](capturas/06-lab45-bloqueo-deadlock.png)
