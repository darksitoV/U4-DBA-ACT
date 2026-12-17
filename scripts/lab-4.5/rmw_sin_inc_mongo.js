// Lab 4.5 MongoDB: contraste lectura-modificacion-escritura sin $inc (condicion de carrera)
const bd = db.getSiblingDB("BDventas");
const n = 50;
for (let i = 0; i < n; i++) {
  const doc = bd.inventario_rmw.findOne({ _id: "prod-1" });
  bd.inventario_rmw.updateOne({ _id: "prod-1" }, { $set: { stock: doc.stock - 1 } });
}
print("Cliente " + CLIENTE + ": termino sus " + n + " ciclos leer y escribir");