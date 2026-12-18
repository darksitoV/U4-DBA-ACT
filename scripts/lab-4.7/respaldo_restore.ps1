# Lab 4.7: respaldo, restauracion de prueba y alerta de espacio en disco
# Ejecutar con: powershell -ExecutionPolicy Bypass -File scripts\lab-4.7\respaldo_restore.ps1
# Las credenciales NO van en este archivo. Si el motor las exige, definir antes
# $env:PGPASSWORD (PostgreSQL) y $env:MONGO_URI (MongoDB, con usuario y clave) en la sesion.
param(
  [string]$ContenedorPg = "dba-u4-pg",
  [string]$ContenedorMongo = "dba-u4-mongo",
  [string]$Motor = "docker",
  [int]$UmbralLibrePct = 15
)

$global:FallaAlerta = $false

function Medir([string]$nombre, [scriptblock]$bloque) {
  $ini = Get-Date
  & $bloque
  $codigo = $LASTEXITCODE
  $fin = Get-Date
  $seg = [math]::Round(($fin - $ini).TotalSeconds, 2)
  Write-Output ("[{0}] inicio={1:yyyy-MM-dd HH:mm:ss} duracion_s={2} codigo_salida={3}" -f $nombre, $ini, $seg, $codigo)
  if ($codigo -ne 0) { $global:FallaAlerta = $true; Write-Output "ALERTA: fallo $nombre (codigo $codigo)" }
}

$mongoUri = if ($env:MONGO_URI) { $env:MONGO_URI } else { "mongodb://localhost:27017" }

Write-Output "=== Verificacion de espacio libre ==="
$disco = Get-PSDrive -Name ((Get-Location).Drive.Name)
$libreGB = [math]::Round($disco.Free / 1GB, 2)
$totalGB = [math]::Round(($disco.Used + $disco.Free) / 1GB, 2)
$pctLibre = [math]::Round(100 * $disco.Free / ($disco.Used + $disco.Free), 2)
Write-Output ("unidad={0} libre_GB={1} total_GB={2} libre_pct={3} umbral_pct={4}" -f $disco.Name, $libreGB, $totalGB, $pctLibre, $UmbralLibrePct)
if ($pctLibre -lt $UmbralLibrePct) { $global:FallaAlerta = $true; Write-Output "ALERTA: espacio libre por debajo del umbral" } else { Write-Output "Espacio libre suficiente" }

Write-Output "=== Respaldo PostgreSQL: pg_dump -Fc ==="
Medir "pg_dump" { & $Motor exec $ContenedorPg bash -c "mkdir -p /tmp/respaldo && pg_dump -U postgres -Fc -f /tmp/respaldo/bdventas.dump bdventas" }
& $Motor exec $ContenedorPg bash -c "ls -l /tmp/respaldo/bdventas.dump && stat -c 'tamano_bytes=%s ubicacion=%n' /tmp/respaldo/bdventas.dump"

Write-Output "=== Restauracion PostgreSQL en bdventas_restore ==="
& $Motor exec $ContenedorPg psql -U postgres -X -q -c "DROP DATABASE IF EXISTS bdventas_restore;" -c "CREATE DATABASE bdventas_restore;"
Medir "pg_restore" { & $Motor exec $ContenedorPg pg_restore -U postgres -d bdventas_restore /tmp/respaldo/bdventas.dump }
& $Motor exec $ContenedorPg psql -U postgres -d bdventas_restore -X -c "SELECT COUNT(*) AS filas_restauradas FROM ventas;"

Write-Output "=== Respaldo MongoDB: mongodump ==="
Medir "mongodump" { & $Motor exec $ContenedorMongo bash -c "rm -rf /tmp/respaldo && mongodump --uri='$mongoUri' --db BDventas --out /tmp/respaldo" }
& $Motor exec $ContenedorMongo du -sb /tmp/respaldo/BDventas

Write-Output "=== Restauracion MongoDB en BDventas_restore ==="
Medir "mongorestore" { & $Motor exec $ContenedorMongo mongorestore --uri="$mongoUri" --nsFrom "BDventas.*" --nsTo "BDventas_restore.*" /tmp/respaldo }
& $Motor exec $ContenedorMongo mongosh "$mongoUri" --quiet --eval "print('documentos_restaurados = ' + db.getSiblingDB('BDventas_restore').Ventas.countDocuments())"

Write-Output "=== Limpieza de bases de prueba y archivos de respaldo ==="
& $Motor exec $ContenedorPg psql -U postgres -X -q -c "DROP DATABASE bdventas_restore;"
& $Motor exec $ContenedorPg rm -rf /tmp/respaldo
& $Motor exec $ContenedorMongo mongosh "$mongoUri" --quiet --eval "db.getSiblingDB('BDventas_restore').dropDatabase(); print('BDventas_restore eliminada')"
& $Motor exec $ContenedorMongo rm -rf /tmp/respaldo

if ($global:FallaAlerta) { Write-Output "RESULTADO: ALERTA, revisar el registro"; exit 1 } else { Write-Output "RESULTADO: OK, respaldos y restauraciones sin errores"; exit 0 }