// Laboratorio 4.3: Diseno y evaluacion de indices en MongoDB
use("BDventas");

function construirLote(inicioId, cantidad) {
  const ciudades = ["Culiacan", "Los Mochis", "Guasave", "Guamuchil", "Mazatlan"];
  const fechaInicio = new Date("2025-01-01T00:00:00Z");
  const msPorDia = 24 * 60 * 60 * 1000;
  const lote = [];
  for (let i = 0; i < cantidad; i++) {
    const n = inicioId + i;
    lote.push({
      _id: n,
      idcliente: ((n * 73) % 2500) + 1,
      fecha_venta: new Date(fechaInicio.getTime() + ((n * 397) % 699) * msPorDia),
      importe: Number((120.0 + ((n * 7919) % 148800) / 10.0).toFixed(2)),
      estado: (n % 2 === 0) ? "Pagada" : "Pendiente",
      ciudad: ciudades[n % ciudades.length]
    });
  }
  return lote;
}

function resumenExplain(exp) {
  return {
    winningPlan: exp.queryPlanner.winningPlan,
    nReturned: exp.executionStats.nReturned,
    executionTimeMillis: exp.executionStats.executionTimeMillis,
    totalKeysExamined: exp.executionStats.totalKeysExamined,
    totalDocsExamined: exp.executionStats.totalDocsExamined
  };
}

print("=== 1. BUSQUEDAS ANTES DE INDICES SECUNDARIOS ===");
printjson({
  por_cliente_antes: resumenExplain(db.Ventas.find({ idcliente: 101 }).explain("executionStats")),
  por_estado_fecha_antes: resumenExplain(
    db.Ventas.find({
      estado: "Pagada",
      fecha_venta: { $gte: ISODate("2026-01-01T00:00:00Z"), $lt: ISODate("2026-02-01T00:00:00Z") }
    }).explain("executionStats")
  )
});

print("=== 2. INSERCION 2000 DOCS CON SOLO INDICE _id ===");
const idxSizeSoloPk = db.Ventas.stats().totalIndexSize;
const lote1 = construirLote(50001, 2000);
const t0 = Date.now();
db.Ventas.insertMany(lote1, { ordered: false });
const msSoloPk = Date.now() - t0;
db.Ventas.deleteMany({ _id: { $gt: 50000 } });
printjson({ totalIndexSize_bytes_solo_pk: idxSizeSoloPk, insercion_2000_ms_solo_pk: msSoloPk });

print("=== 3. CREACION DE INDICE SIMPLE Y COMPUESTO ===");
db.Ventas.createIndex({ idcliente: 1 }, { name: "idx_ventas_cliente" });
db.Ventas.createIndex({ estado: 1, fecha_venta: -1 }, { name: "idx_ventas_estado_fecha" });
printjson(db.Ventas.getIndexes());

print("=== 4. BUSQUEDAS DESPUES DE CREAR INDICES ===");
printjson({
  por_cliente_despues: resumenExplain(db.Ventas.find({ idcliente: 101 }).explain("executionStats")),
  por_estado_fecha_despues: resumenExplain(
    db.Ventas.find({
      estado: "Pagada",
      fecha_venta: { $gte: ISODate("2026-01-01T00:00:00Z"), $lt: ISODate("2026-02-01T00:00:00Z") }
    }).explain("executionStats")
  )
});

print("=== 5. COSTO DE ESCRITURA: 2 INDICES RECOMENDADOS VS 5 INDICES ===");
const idxSizeRec = db.Ventas.stats().totalIndexSize;
const lote2 = construirLote(50001, 2000);
const t1 = Date.now();
db.Ventas.insertMany(lote2, { ordered: false });
const msRec = Date.now() - t1;
db.Ventas.deleteMany({ _id: { $gt: 50000 } });

db.Ventas.createIndex({ ciudad: 1 }, { name: "idx_tmp_ciudad" });
db.Ventas.createIndex({ importe: 1 }, { name: "idx_tmp_importe" });
db.Ventas.createIndex({ fecha_venta: 1 }, { name: "idx_tmp_fecha" });

const idxSizeSobre = db.Ventas.stats().totalIndexSize;
const lote3 = construirLote(50001, 2000);
const t2 = Date.now();
db.Ventas.insertMany(lote3, { ordered: false });
const msSobre = Date.now() - t2;

// Limpiar indices temporales y docs > 50000
db.Ventas.dropIndex("idx_tmp_ciudad");
db.Ventas.dropIndex("idx_tmp_importe");
db.Ventas.dropIndex("idx_tmp_fecha");
db.Ventas.deleteMany({ _id: { $gt: 50000 } });

printjson({
  totalIndexSize_recomendados: idxSizeRec,
  insercion_2000_ms_recomendados: msRec,
  totalIndexSize_sobrecargados: idxSizeSobre,
  insercion_2000_ms_sobrecargados: msSobre,
  conteo_final_ventas: db.Ventas.countDocuments(),
  indices_finales: db.Ventas.getIndexes().map(x => x.name)
});
