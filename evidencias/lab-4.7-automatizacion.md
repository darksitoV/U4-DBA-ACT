# Laboratorio 4.7: Automatización segura de respaldo y restauración

Integrante: Javier Esaú Zaragoza Cervantes (@JavierEsau8001)
Script: scripts/lab-4.7/respaldo_restore.ps1
Salida cruda: evidencias/salidas/lab-4.7-respaldo-restore.txt

## Ficha de práctica

| Elemento | Registro del estudiante |
| :--- | :--- |
| Motor y versión | PostgreSQL 16.15 (`pg_dump`, `pg_restore`) y MongoDB 7.0.43 (`mongodump`, `mongorestore`) |
| Fecha / equipo | 2026-12-17 / contenedores Docker `dba-u4-pg` y `dba-u4-mongo`, disco C: del equipo anfitrión |
| Objetivo de la prueba | Automatizar respaldos de ambos motores, restaurarlos en bases de prueba, medirlos y definir una alerta |
| Comando o consulta ejecutada | `pg_dump -Fc`, `pg_restore` a `bdventas_restore`, `mongodump --db BDventas`, `mongorestore` a `BDventas_restore` y conteos finales |
| Resultado antes | Sin respaldos ni forma de probar la recuperación |
| Cambio aplicado | Script PowerShell que mide tiempos, códigos de salida, tamaños y espacio libre, y que limpia las bases y archivos temporales |
| Resultado después | Los 4 comandos terminaron con código 0 y se recuperaron 50,000 filas en PostgreSQL y 50,000 documentos en MongoDB |
| Interpretación y conclusión | Un respaldo solo sirve si se prueba su restauración; el script deja el registro necesario y falla con código distinto de 0 cuando algo sale mal o falta espacio |
| Evidencia (archivo) | evidencias/salidas/lab-4.7-respaldo-restore.txt y captura 08 |

## 1. Registro del respaldo y la restauración

| Operación | Duración | Código de salida | Tamaño y ubicación |
| :--- | :--- | :--- | :--- |
| `pg_dump -Fc` de `bdventas` | 0.51 s | 0 | 651,219 bytes en `/tmp/respaldo/bdventas.dump` dentro del contenedor |
| `pg_restore` a `bdventas_restore` | 0.52 s | 0 | Base de prueba con 50,000 filas |
| `mongodump` de `BDventas` | 0.32 s | 0 | 5,400,432 bytes en `/tmp/respaldo/BDventas` dentro del contenedor |
| `mongorestore` a `BDventas_restore` | 1.50 s | 0 | 50,000 documentos restaurados, 0 fallidos, con los índices `idx_ventas_cliente` e `idx_ventas_estado_fecha` |

Fecha de la ejecución: 2026-12-17, a las 11:36 hora local. Los conteos de verificación fueron `SELECT COUNT(*) FROM ventas;` igual a 50,000 en `bdventas_restore` y `countDocuments()` igual a 50,000 en `BDventas_restore.Ventas`. Al terminar, el script eliminó `bdventas_restore`, `BDventas_restore` y las carpetas de respaldo, para no dejar archivos `.dump` ni `.bson` que se suban a Git.

## 2. Seguridad de credenciales

El script no contiene contraseñas. Si el motor las exige, se toman de variables de entorno de la sesión: `$env:PGPASSWORD` para PostgreSQL y `$env:MONGO_URI` (con usuario y clave) para MongoDB, o de un archivo `.pgpass` fuera del repositorio. En este laboratorio los contenedores son locales y no expuestos, por eso `docker exec` no pidió clave.

## 3. Programación en horario de laboratorio

Se documenta la ejecución controlada y la forma de programarla con el Programador de tareas de Windows, todos los días a las 02:00:

```
schtasks /Create /SC DAILY /ST 02:00 /TN "RespaldoU4" /TR "powershell -NoProfile -ExecutionPolicy Bypass -File C:\ruta\U4-DBA-ACT\scripts\lab-4.7\respaldo_restore.ps1"
```

En Linux o WSL el equivalente es una línea de `cron`. En esta práctica solo se ejecutó el script de forma manual, sin dejar una tarea programada permanente.

## 4. Alerta por fallo o poco espacio

El script revisa el espacio libre de la unidad antes de respaldar. En la ejecución midió 156.37 GB libres de 952.08 GB, es decir 16.42 % libre, con un umbral configurable de 15 % (parámetro `-UmbralLibrePct`), así que no hubo alerta. Si el porcentaje libre baja del umbral, o si cualquiera de los comandos devuelve un código distinto de 0, el script imprime `ALERTA`, y termina con `exit 1`. Ese código de salida es el que usaría el programador de tareas o una herramienta de monitoreo para enviar un correo o un mensaje al administrador.

Diseño de la alerta:

| Condición | Umbral | Severidad | Acción |
| :--- | :--- | :--- | :--- |
| Respaldo o restauración con código distinto de 0 | Cualquier fallo | Crítica | Revisar el registro, repetir el respaldo y avisar al responsable |
| Espacio libre en disco | Menos del 15 % | Alta | Borrar respaldos viejos o ampliar el disco antes del siguiente respaldo |
| Restauración con conteo distinto de 50,000 | Cualquier diferencia | Crítica | Considerar el respaldo inválido y generar otro |

## 5. Captura de consola

Al tomar la captura en un segundo equipo con la unidad C casi llena (0.65 GB libres, 0.33 %), saltó realmente la alerta de espacio libre por debajo del umbral de 15 %, aunque las cuatro operaciones de respaldo y restauración terminaron con código 0 y 50,000 registros verificados.

![Respaldo y restauración de PostgreSQL y MongoDB](capturas/08-lab47-respaldo-restore.png)
