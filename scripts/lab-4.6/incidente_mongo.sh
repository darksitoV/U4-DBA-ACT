#!/bin/bash
# Lab 4.6 MongoDB: operacion lenta controlada vista con currentOp y cancelada con killOp
M="mongosh --quiet"
echo "=== Operacion lenta en segundo plano (filtro con \$where y sleep) ==="
$M --eval 'const r = db.getSiblingDB("BDventas").Ventas.find({ $where: "sleep(200) || this.importe > 100" }).limit(30).toArray(); print("documentos devueltos = " + r.length)' > /tmp/mlenta.txt 2>&1 &
sleep 2
echo "--- currentOp activo sobre BDventas.Ventas ---"
$M --eval 'const ops = db.getSiblingDB("admin").aggregate([{ $currentOp: { allUsers: true } }, { $match: { active: true, ns: "BDventas.Ventas" } }]).toArray(); ops.forEach(o => printjson({ opid: o.opid, op: o.op, ns: o.ns, secs_running: o.secs_running, planSummary: o.planSummary, filtro: o.command.filter }));'
echo "--- Mitigacion con killOp ---"
$M --eval 'const ops = db.getSiblingDB("admin").aggregate([{ $currentOp: { allUsers: true } }, { $match: { active: true, ns: "BDventas.Ventas" } }]).toArray(); ops.forEach(o => { printjson(db.getSiblingDB("admin").killOp(o.opid)); });'
wait
echo "--- Salida de la sesion lenta ---"; cat /tmp/mlenta.txt