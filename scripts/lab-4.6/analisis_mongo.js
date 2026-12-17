// Lab 4.6 MongoDB: consulta analizada con executionStats
const bd = db.getSiblingDB("BDventas");
print("=== Paso 4: executionStats de filtro sin indice (ciudad e importe) ===");
const p = bd.Ventas.find({ ciudad: "Culiacan", importe: { $gt: 14000 } }).explain("executionStats");
const es = p.executionStats;
printjson({ etapa: p.queryPlanner.winningPlan.stage || p.queryPlanner.winningPlan.queryPlan.stage, nReturned: es.nReturned, totalDocsExamined: es.totalDocsExamined, totalKeysExamined: es.totalKeysExamined, executionTimeMillis: es.executionTimeMillis });
print("=== Paso 5: mitigacion, comparar con indice temporal ===");
bd.Ventas.createIndex({ ciudad: 1, importe: 1 }, { name: "idx_tmp_ciudad_importe" });
const p2 = bd.Ventas.find({ ciudad: "Culiacan", importe: { $gt: 14000 } }).explain("executionStats");
const e2 = p2.executionStats;
printjson({ nReturned: e2.nReturned, totalDocsExamined: e2.totalDocsExamined, totalKeysExamined: e2.totalKeysExamined, executionTimeMillis: e2.executionTimeMillis });
bd.Ventas.dropIndex("idx_tmp_ciudad_importe");
print("indice temporal eliminado; indices actuales:");
printjson(bd.Ventas.getIndexes().map(i => i.name));