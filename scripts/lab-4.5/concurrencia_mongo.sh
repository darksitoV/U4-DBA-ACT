M="mongosh --quiet"
echo "=== Parte 1: updateOne con \$inc, dos clientes, 50 decrementos cada uno ==="
$M --eval 'db.getSiblingDB("BDventas").inventario_demo.drop(); db.getSiblingDB("BDventas").inventario_demo.insertOne({_id:"prod-1", stock:100}); print("stock inicial = 100")'
$M --eval 'var CLIENTE="A"' --file /tmp/inc.js > /tmp/ia.txt &
$M --eval 'var CLIENTE="B"' --file /tmp/inc.js > /tmp/ib.txt &
wait
cat /tmp/ia.txt /tmp/ib.txt
$M --eval 'printjson(db.getSiblingDB("BDventas").inventario_demo.findOne({_id:"prod-1"}))'
echo "=== Parte 2: contraste leer y luego escribir sin \$inc ==="
$M --eval 'db.getSiblingDB("BDventas").inventario_rmw.drop(); db.getSiblingDB("BDventas").inventario_rmw.insertOne({_id:"prod-1", stock:100}); print("stock inicial = 100")'
$M --eval 'var CLIENTE="A"' --file /tmp/rmw.js > /tmp/ra.txt &
$M --eval 'var CLIENTE="B"' --file /tmp/rmw.js > /tmp/rb.txt &
wait
cat /tmp/ra.txt /tmp/rb.txt
$M --eval 'printjson(db.getSiblingDB("BDventas").inventario_rmw.findOne({_id:"prod-1"}))'
echo "=== Limpieza ==="
$M --eval 'const b=db.getSiblingDB("BDventas"); b.inventario_demo.drop(); b.inventario_rmw.drop(); print("colecciones temporales eliminadas; Ventas = " + b.Ventas.countDocuments())'