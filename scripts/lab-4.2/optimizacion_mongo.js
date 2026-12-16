// Laboratorio 4.2: Optimizacion comparativa en MongoDB (sin indices secundarios)
use("BDventas");

print("=== 1. CONSULTA SIN OPTIMIZAR ($expr + todos los campos) ===");
const pSinOpt = db.Ventas.find({
  estado: "Pagada",
  $expr: {
    $and: [
      { $eq: [{ $year: "$fecha_venta" }, 2026] },
      { $eq: [{ $month: "$fecha_venta" }, 1] }
    ]
  }
}).explain("executionStats");
printjson({
  winningPlan: pSinOpt.queryPlanner.winningPlan,
  executionStats: {
    nReturned: pSinOpt.executionStats.nReturned,
    executionTimeMillis: pSinOpt.executionStats.executionTimeMillis,
    totalKeysExamined: pSinOpt.executionStats.totalKeysExamined,
    totalDocsExamined: pSinOpt.executionStats.totalDocsExamined
  }
});

print("=== 2. CONSULTA REESCRITA (rango ISODate + proyeccion minima) ===");
const pOpt = db.Ventas.find(
  {
    estado: "Pagada",
    fecha_venta: {
      $gte: ISODate("2026-01-01T00:00:00Z"),
      $lt: ISODate("2026-02-01T00:00:00Z")
    }
  },
  { idcliente: 1, importe: 1, _id: 0 }
).explain("executionStats");
printjson({
  winningPlan: pOpt.queryPlanner.winningPlan,
  executionStats: {
    nReturned: pOpt.executionStats.nReturned,
    executionTimeMillis: pOpt.executionStats.executionTimeMillis,
    totalKeysExamined: pOpt.executionStats.totalKeysExamined,
    totalDocsExamined: pOpt.executionStats.totalDocsExamined
  }
});

print("=== 3. ESTADISTICAS DE LA COLECCION Ventas ===");
const s = db.Ventas.stats();
printjson({
  ns: s.ns,
  count: s.count,
  size: s.size,
  avgObjSize: s.avgObjSize,
  storageSize: s.storageSize,
  nindexes: s.nindexes,
  totalIndexSize: s.totalIndexSize
});

print("=== 4. PAGINACION: skip(40000) vs cursor por _id ===");
const pSkip = db.Ventas.find({}, { _id: 1, fecha_venta: 1, importe: 1 })
  .sort({ _id: 1 })
  .skip(40000)
  .limit(100)
  .explain("executionStats");
const pKey = db.Ventas.find({ _id: { $gt: 40000 } }, { _id: 1, fecha_venta: 1, importe: 1 })
  .sort({ _id: 1 })
  .limit(100)
  .explain("executionStats");
printjson({
  skip_40000: {
    nReturned: pSkip.executionStats.nReturned,
    executionTimeMillis: pSkip.executionStats.executionTimeMillis,
    totalKeysExamined: pSkip.executionStats.totalKeysExamined,
    totalDocsExamined: pSkip.executionStats.totalDocsExamined
  },
  keyset_gt_40000: {
    nReturned: pKey.executionStats.nReturned,
    executionTimeMillis: pKey.executionStats.executionTimeMillis,
    totalKeysExamined: pKey.executionStats.totalKeysExamined,
    totalDocsExamined: pKey.executionStats.totalDocsExamined
  }
});
