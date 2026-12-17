// Lab 4.5 MongoDB: actualizacion atomica $inc con dos clientes concurrentes
// Uso: dos procesos mongosh en paralelo con --eval "var CLIENTE='A'" y "var CLIENTE='B'"
const bd = db.getSiblingDB("BDventas");
const n = 50;
let ok = 0;
for (let i = 0; i < n; i++) {
  const r = bd.inventario_demo.updateOne({ _id: "prod-1" }, { $inc: { stock: -1 } });
  ok += r.modifiedCount;
}
print("Cliente " + CLIENTE + ": actualizaciones aplicadas = " + ok);