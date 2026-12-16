// Laboratorio 4.4: Diseno documental y agregaciones en MongoDB (items 16 a 19)
use("BDventas");

print("=== 1. CONSULTA FILTRADA Y ORDENADA CON INDICE COMPUESTO ===");
const expSort = db.Ventas.find({ estado: "Pagada" })
  .sort({ fecha_venta: -1 })
  .limit(10)
  .explain("executionStats");
printjson({
  winningPlan: expSort.queryPlanner.winningPlan,
  nReturned: expSort.executionStats.nReturned,
  executionTimeMillis: expSort.executionStats.executionTimeMillis,
  totalKeysExamined: expSort.executionStats.totalKeysExamined,
  totalDocsExamined: expSort.executionStats.totalDocsExamined
});

print("=== 2. PIPELINE DE VENTAS AGRUPADAS POR CLIENTE (TOP 10) ===");
const pipeline = [
  { $match: { estado: "Pagada" } },
  {
    $group: {
      _id: "$idcliente",
      totalVentas: { $sum: "$importe" },
      operaciones: { $sum: 1 }
    }
  },
  { $sort: { totalVentas: -1 } },
  { $limit: 10 }
];
const topClientes = db.Ventas.aggregate(pipeline).toArray();
const expAgg = db.Ventas.explain("executionStats").aggregate(pipeline);
printjson({
  top_10_clientes: topClientes,
  explain_stages: expAgg.stages ? expAgg.stages[0] : expAgg.queryPlanner
});

print("=== 3. COMPARATIVA DE DISENO: REFERENCIADO VS DESNORMALIZADO ===");
db.clientes_ref.drop();
db.ventas_ref.drop();
db.ventas_emb.drop();

db.clientes_ref.insertOne({
  _id: 101,
  nombre: "Carlos Mendoza",
  ciudad: "Culiacan",
  correo: "carlos@tienda.test"
});
db.ventas_ref.insertMany([
  { _id: 1, idcliente: 101, fecha_venta: ISODate("2026-01-10T10:00:00Z"), importe: 850.00, estado: "Pagada" },
  { _id: 2, idcliente: 101, fecha_venta: ISODate("2026-02-02T09:15:00Z"), importe: 1200.00, estado: "Pagada" }
]);

db.ventas_emb.insertMany([
  {
    _id: 1,
    fecha_venta: ISODate("2026-01-10T10:00:00Z"),
    importe: 850.00,
    estado: "Pagada",
    cliente: { idcliente: 101, nombre: "Carlos Mendoza", ciudad: "Culiacan" }
  },
  {
    _id: 2,
    fecha_venta: ISODate("2026-02-02T09:15:00Z"),
    importe: 1200.00,
    estado: "Pagada",
    cliente: { idcliente: 101, nombre: "Carlos Mendoza", ciudad: "Culiacan" }
  }
]);

const resLookup = db.ventas_ref.aggregate([
  { $match: { _id: 1 } },
  {
    $lookup: {
      from: "clientes_ref",
      localField: "idcliente",
      foreignField: "_id",
      as: "cliente_info"
    }
  }
]).toArray();
const resEmb = db.ventas_emb.findOne({ _id: 1 });
printjson({ lectura_referenciada_lookup: resLookup, lectura_desnormalizada: resEmb });

// Limpiar colecciones temporales de comparativa
db.clientes_ref.drop();
db.ventas_ref.drop();
db.ventas_emb.drop();

print("=== 4. INDICES ACTIVOS EN Ventas ===");
printjson(db.Ventas.getIndexes());
