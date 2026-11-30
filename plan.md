Warning: truncated output (original token count: 51486)
Total output lines: 941

# Plan de historias de CRUMAFOOD

## MP-01 completada: comprar presentaciones comerciales y convertirlas a unidad base

### Historia

Como responsable de compras, quiero registrar la presentaciÃ³n y el precio comercial de cada compra y convertir la cantidad a la unidad base de la materia prima, para comparar y recibir compras sin duplicar artÃ­culos.

### MÃ³dulo propietario y fuentes de verdad

**Purchasing/Procurement** es propietario de las Ã³rdenes, presentaciones y condiciones comerciales. **Catalog** mantiene la unidad base. **Warehouse** registra la recepciÃ³n fÃ­sica y la aceptaciÃ³n o rechazo explÃ­citos. **Inventory** conserva lotes, saldos y valoraciÃ³n. El flujo coordina estos datos sin crear escritores competidores.

### Criterios de aceptaciÃ³n aprobados

- [x] Dada una orden en borrador, cuando se agrega una materia prima en su unidad base o en una presentaciÃ³n comercial conocida al comprar, entonces el renglÃ³n conserva la presentaciÃ³n y el precio acordados para esa compra, convierte la cantidad a la unidad base, muestra el importe comercial como referencia y permite comparar su costo por kg o litro. La compra directa en unidad base admite cantidades fraccionarias; las presentaciones cerradas requieren unidades enteras. El cÃ¡lculo usa la precisiÃ³n existente y no reconstruye el importe desde un costo unitario previamente redondeado.
- [x] Dada una orden con presentaciÃ³n solicitada, cuando se registra una recepciÃ³n parcial, entonces solo las cantidades aceptadas explÃ­citamente y conformes con la presentaciÃ³n solicitada se contabilizan como recibidas; un bulto abierto o incompleto puede rechazarse y queda pendiente la cantidad no recibida. No se crea un subsistema de rechazos sin revisar el mecanismo existente.
- [x] Dada una orden con flete, cuando se agregan, modifican o retiran renglones, entonces se conserva el flete y el total se recalcula como productos mÃ¡s flete. El flete no afecta el costo promedio de inventario; las compras anteriores conservan su interpretaciÃ³n en unidad base y sus importes histÃ³ricos.

### Reglas de negocio fijadas

- La presentaciÃ³n varÃ­a por compra y cada materia prima aparece como mÃ¡ximo en una presentaciÃ³n por orden. La misma materia prima puede comprarse a varios proveedores, pero cada orden tiene un solo proveedor.
- El precio se captura por presentaciÃ³n; el contenido de la presentaciÃ³n se conoce al comprar (por ejemplo, 2 bultos de 25 kg equivalen a 50 kg). No se crean materias primas por empaque.
- Se permiten compras directas en unidad base con cantidad fraccionaria; las cantidades de presentaciones cerradas son enteras.
- Se permiten recepciones parciales. Solo una confirmaciÃ³n explÃ­cita de aceptaciÃ³n incrementa lo recibido; presentaciones abiertas o incompletas se rechazan y mantienen saldo pendiente.
- No se usan descuentos. Cada compra tiene un importe de flete que puede ser cero. Total = importe de productos + flete; el promedio de inventario usa el costo del producto convertido a la unidad base y excluye el flete.
- Cambiar el proveedor en una orden borrador conserva los renglones para revisiÃ³n y correcciÃ³n manual de precios; no recalcula precios. Una orden confirmada no se modifica: la alternativa temporal es crear otro borrador.
- Los renglones histÃ³ricos existentes se interpretan en unidad base, sin asignarles presentaciones ni recalcular sus importes.

### Plan aprobado

1. Seguir el recorrido existente de renglones de compra, recepciÃ³n, lotes y valoraciÃ³n; confirmar productores, consumidores, permisos, precisiÃ³n y mecanismo vigente de rechazo fÃ­sico.
2. Capturar por renglÃ³n la presentaciÃ³n y su contenido junto con el precio comercial de esa compra; convertir a cantidad base conservando el importe del producto como referencia y mostrando el costo equivalente por kg/litro con la precisiÃ³n existente.
3. Proteger validaciones y cÃ¡lculos en servidor/base de datos para que cantidad, conversiÃ³n, importe y totales se guarden coherentemente; conservar cambios de renglones y flete dentro del total de la orden.
4. Integrar recepciÃ³n parcial y decisiÃ³n explÃ­cita de aceptar o rechazar la presentaciÃ³n solicitada; solo lo aceptado se contabiliza y el saldo restante queda pendiente.
5. Preservar los renglones histÃ³ricos y verificar el recorrido con pruebas enfocadas y navegador, separando las pruebas locales, SQL, cÃ¡lculos de costos y validaciÃ³n manual.

### Pruebas aprobadas

| Caso | Capa |
|---|---|
| Compra directa en unidad base con cantidad fraccionaria | Formulario/contrato de renglÃ³n |
| PresentaciÃ³n cerrada con unidades enteras y conversiÃ³n (2 Ã— 25 kg = 50 kg) | Formulario/servidor y persistencia |
| DivisiÃ³n no exacta: importe comercial no reconstruido desde costo unitario redondeado | Contrato/RPC o integraciÃ³n SQL |
| RecepciÃ³n parcial, aceptaciÃ³n explÃ­cita y rechazo de presentaciÃ³n abierta o incompleta | Flujo de recepciÃ³n y SQL |
| Agregar, modificar y retirar renglones conserva el flete y recalcula productos + flete | IntegraciÃ³n de orden de compra |
| Flete excluido del costo promedio y costos basados en precio del producto convertido | IntegraciÃ³n Inventory/SQL |
| Renglones histÃ³ricos mantienen unidad base e importes existentes | IntegraciÃ³n SQL |
| Recorrido completo de compra y recepciÃ³n con valores conocidos | VerificaciÃ³n manual en navegador |

### Fuera de alcance

- MP-02, que permanece pendiente como P2; no modificar Ã³rdenes confirmadas.
- Recetas y Ã³rdenes de producciÃ³n.
- Descuentos, mÃºltiples proveedores en una orden y cambios de conversiones histÃ³ricas.
- Recalcular compras antiguas o asignarles presentaciones inventadas.

### Estado de ejecuciÃ³n

- ImplementaciÃ³n integrada por PR #126 en `main` (`08bce90f`).
- CI aprobÃ³ typecheck, lint, pruebas, build, `db:verify` (reconstrucciÃ³n, migraciÃ³n, prueba SQL de presentaciones y tipos generados) y Storybook.
- La migraciÃ³n `20261108010000_add_purchase_order_presentations.sql` se aplicÃ³ en Supabase de desarrollo `poglpqvmbrfcvtuspvtx` el 2026-11-09, tras reconciliar el historial con autorizaciÃ³n explÃ­cita.
- Recorrido manual de compra, recepciÃ³n y Calidad completado en desarrollo el 2026-11-09; evidencia y valores abajo.
- El promedio observado de $28.1667/kg coincide con incorporar 25 kg a $30/kg al saldo previo de 5 kg a $19/kg. MP-02 permanece pendiente como P2.


### Evidencia manual MP-01 (2026-11-09)

| Caso | Resultado observado en Supabase de desarrollo `poglpqvmbrfcvtuspvtx` |
|---|---|
| Compra directa fraccionaria | `PO-20261109-019593` (`d375f138-c49f-40f7-aab9-54f42358237d`): 2.5 kg a $19/kg, importe/total $47.50. La cantidad fraccionaria se guardÃ³. |
| PresentaciÃ³n comercial y flete | `PO-20261109-8B53C4` (`33d768a9-5fe0-47cf-a3af-b29042d1b630`): 2 bultos Ã— 25 kg a $750 = 50 kg y $1,500 de producto; $100 de flete dieron total $1,600. Cambiar temporalmente a $800 conservÃ³ flete y recalculÃ³ total a $1,700; al restaurar $750 volviÃ³ a $1,600 antes de liberar. |
| RecepciÃ³n parcial y rechazo | Se aceptÃ³ un lote de 25 kg a $30/kg en cuarentena (`MP01-MANUAL-LOT-20261109-A`, `057fa979-ece1-4560-a433-5c0c2522c2fa`). Quedaron 25 kg pendientes. La presentaciÃ³n incompleta rechazada no generÃ³ otro lote y siguiÃ³ pendiente. |
| LiberaciÃ³n de Calidad y promedio | Antes: 5 kg, promedio $19/kg, `last_cost` $19/kg. Tras liberar 25 kg a $30/kg: saldo 30 kg, promedio $28.1667/kg, `last_cost` y costo del lote $30/kg. El flete de $100 no se incorporÃ³ al costo promedio. |

## MP-02 completada: cambiar el proveedor de un borrador

### Historia y propiedad

Como responsable de compras, quiero cambiar el proveedor de una orden borrador conservando sus renglones, para revisar y corregir sus precios antes de confirmarla. **Procurement** es el mÃ³dulo propietario de Ã³rdenes, proveedores y condiciones comerciales.

### Criterios aprobados

- [x] Dada una orden borrador con renglones, cuando se guarda otro proveedor disponible, entonces la orden conserva sus renglones, precios, importes, flete y total.
- [x] Dada una orden borrador despuÃ©s de cambiar proveedor, cuando se corrige manualmente el precio de un renglÃ³n, entonces el sistema recalcula productos + flete; cambiar proveedor por sÃ­ solo no recalcula los precios.
- [x] Dada una orden cuyo estado ya no es `draft`, cuando se intenta cambiar el proveedor, entonces se rechaza la operaciÃ³n y no se modifica la orden.

### Plan y pruebas aprobados

1. AÃ±adir el selector de proveedor disponible al detalle de la orden en borrador; conservar lectura sin controles de ediciÃ³n fuera de `draft`.
2. Validar autorizaciÃ³n y proveedor con la regla vigente; actualizar solo `supplier_id` y `updated_at`, condicionando la escritura a `status = draft` y exigiendo que se afecte/retorne una fila.
3. Comprobar mediante prueba de persistencia que cambiar proveedor mantiene todos los renglones y valores monetarios; cubrir proveedor no disponible y orden no borrador.
4. En una prueba independiente, cambiar manualmente el precio con cantidad y presentaciÃ³n constantes y comprobar el total de productos mÃ¡s flete.
5. Ejecutar pruebas locales y CI; recorrer el flujo en navegador cuando estÃ© disponible. Registrar pruebas locales, SQL/CI y recorrido manual por separado.

### Fuera de alcance

No cambiar proveedor en Ã³rdenes confirmadas; no modificar precios automÃ¡ticamente al cambiar proveedor; no permitir mÃ¡s de un proveedor por orden. Para una compra confirmada con otro proveedor, la alternativa vigente es crear otro borrador.

### Cierre y evidencia (2026-11-10)

- Implementados el contrato de captura, la acciÃ³n protegida por `procurement.order.manage`, la validaciÃ³n del proveedor activo/no eliminado, la escritura limitada a `supplier_id` y `updated_at` con condiciÃ³n `draft` y verificaciÃ³n de fila afectada, y el selector del detalle solo para borradores.
- Pruebas automatizadas locales focales y adyacentes: 85 aprobadas en 9 archivos; typecheck, lint focal y `git diff --check` aprobados. `supabase/tests/database/purchase_order_presentations.sql` ahora contiene casos separados de conservaciÃ³n de renglones/valores al cambiar proveedor y de correcciÃ³n manual de precio conservando flete; el SQL no se ejecutÃ³ localmente.
- Recorrido manual en `localhost:3000`: borrador `PO-20261110-C9CA18`, con un renglÃ³n de 2.5 kg a $19/kg ($47.50) y flete de $100 (total $147.50). Se cambiÃ³ de Antojos to go a `Proveedor prueba MP-02 20261110`; la orden y la lista conservaron renglÃ³n e importes. Al cambiar manualmente el precio a $20, productos subiÃ³ a $50 y total a $150, con flete en $100; al restaurar $19, el total volviÃ³ a $147.50.
- Recorrido manual de estado no editable: la orden parcialmente recibida `PO-20261109-8B53C4` muestra Antojos to go sin control Guardar proveedor.
- CI del PR #129 aprobÃ³ incluyendo la ejecuciÃ³n de `supabase/tests/database/purchase_order_presentations.sql` sobre el commit `6c56f840`; workflow 4193 terminÃ³ en Ã©xito. El PR se fusionÃ³ en `main` como `7fa3bf93`.
- MP-02 queda completada. El proveedor temporal y la orden borrador se conservan en el entorno de prueba; no se liberÃ³ ni recibiÃ³ esta orden.


---

## Historia completada: definir y proteger la unidad base de materias primas

### Historia

Como administrador de catÃ¡logo, quiero definir la unidad base de una materia prima y protegerla cuando tenga operaciones asociadas, para evitar reinterpretar sus cantidades histÃ³ricas.

### MÃ³dulo propietario

**Catalog**, segÃºn `docs/architecture/business-core.md`: es propietario de las unidades base y datos maestros. Inventory conserva la propiedad de movimientos, saldos y lotes. No se moverÃ¡n archivos en esta historia; la ubicaciÃ³n actual del formulario y contrato queda como deuda documentada.

### Criterios de aceptaciÃ³n aprobados

- [x] Dado que se crea una materia prima, cuando se guarda, entonces el formulario exige una unidad base activa y no eliminada, el servidor vuelve a validarla y la materia prima se guarda con ella; una solicitud sin unidad o con una unidad invÃ¡lida se rechaza. Pruebas locales del formulario, repositorio y acciÃ³n aprobadas.
- [x] Dada una materia prima con referencias operativas, cuando se intenta cambiar o quitar su unidad base, entonces la operaciÃ³n se rechaza en la base de datos y conserva Ã­ntegro el registro, incluidos los demÃ¡s datos enviados en esa actualizaciÃ³n. Si se guarda otro dato sin cambiar la unidad, la ediciÃ³n se permite, incluso cuando la unidad histÃ³rica sea `NULL`. Fixtures SQL ejecutados manualmente; navegador confirmÃ³ ediciÃ³n sin cambiar unidad y rechazo sin actualizaciÃ³n parcial.
- [x] Dada una materia prima sin referencias operativas, cuando se le asigna o cambia a una unidad vÃ¡lida, entonces el cambio se guarda. La comprobaciÃ³n de referencias y la mutaciÃ³n estÃ¡n protegidas frente a operaciones concurrentes; una consulta previa solo desde la aplicaciÃ³n no satisface el criterio. El fixture SQL de unidad sin referencias pasÃ³; las carreras `raw_material_lots` e `inventory_movements` se probaron en ambas direcciones con dos sesiones.

### Referencias operativas que bloquean cambiar o asignar la unidad

La comprobaciÃ³n contempla registros existentes sin filtrar por estado, borrado lÃ³gico, cantidad actual o saldo: un borrador, un histÃ³rico, un lote agotado o una lÃ­nea con cantidad cero siguen siendo una referencia.

#### Referencias directas

| Tabla | RelaciÃ³n con la materia prima | Motivo |
|---|---|---|
| `purchase_requisition_items` | `raw_material_id` | Conserva cantidades requeridas, disponibles y de compra; incluye requisiciones en borrador e histÃ³ricas. |
| `purchase_order_items` | `raw_material_id` | Conserva cantidad, costo y cantidad recibida; incluye Ã³rdenes en cualquier estado, tambiÃ©n borradores. |
| `recipe_items` | `raw_material_id` | Conserva el ingrediente y cantidad de recetas. |
| `production_order_items` | `raw_material_id` | Conserva cantidades planeadas y consumidas en Ã³rdenes de producciÃ³n. |
| `production_lot_consumptions` | `raw_material_id` | Registro histÃ³rico de consumo por lote de producciÃ³n. |
| `production_lot_traceability` | `raw_material_id` | Conserva trazabilidad y cantidad consumida desde el lote de materia prima. |
| `raw_material_lots` | `raw_material_id` | Conserva cantidad, costo, ubicaciÃ³n y estado del lote, incluso en cero o agotado. |

#### Referencias polimÃ³rficas

| Tabla | CondiciÃ³n |
|---|---|
| `inventory_movements` | `item_type = 'raw_material' AND item_id = raw_material.id` |
| `inventory_lots` | `item_type = 'raw_material' AND item_id = raw_material.id` |
| `inventory_reservations` | `item_type = 'raw_material' AND item_id = raw_material.id`; incluir reservas de cualquier estado. |

#### Referencias indirectas mediante pedido o lote

| Tabla | RelaciÃ³n |
|---|---|
| `purchase_receipt_items` | `purchase_order_item_id` enlaza con `purchase_order_items.raw_material_id`; `raw_material_lot_id` enlaza con `raw_material_lots.raw_material_id`. Conserva cantidades recibidas. |
| `production_order_consumptions` | `raw_material_lot_id` enlaza con `raw_material_lots.raw_material_id`; conserva cantidades consumidas. |
| `production_material_consumption_operations` | `raw_material_lot_id` enlaza con `raw_material_lots.raw_material_id`; conserva operaciones de consumo e idempotencia. |
| `quality_inspections` y `quality_release_decisions` | Sus referencias a `raw_material_lots` identifican materia prima e inspecciÃ³n/liberaciÃ³n histÃ³ricas. |

La tabla `recipes` representa recetas y su propia unidad de rendimiento; no identifica ingredientes. Los ingredientes consumidos por este flujo estÃ¡n en `recipe_items`. La columna `raw_materials.unit_of_measure_id` tiene una FK a `units_of_measure`; no se modificarÃ¡ ni completarÃ¡ automÃ¡ticamente para datos existentes.

### Plan aprobado

1. En el formulario de alta, exigir una unidad seleccionada. En el contrato/servidor, exigir y comprobar que el ID corresponde a una unidad activa y no eliminada antes de insertar.
2. Permitir ediciones sin cambio de unidad, incluyendo materiales histÃ³ricos con `unit_of_measure_id IS NULL`. El envÃ­o de la unidad igual a la existente no cuenta como cambio.
3. Proteger en la base de datos el cambio o asignaciÃ³n de unidad con referencias. El guardado rechazado debe ser atÃ³mico y conservar tanto la unidad como todos los demÃ¡s campos del registro.
4. Hacer que el bloqueo y la creaciÃ³n de nuevas referencias se serialicen de modo que una carrera concurrente no permita cambiar la unidad mientras otra transacciÃ³n agrega una referencia.
5. No migrar unidades faltantes, reinterpretar cantidades, agregar campos/tablas, rediseÃ±ar conversiones ni mover archivos. Los materiales histÃ³ricos con unidad nula y referencias no reciben una unidad en esta historia.

### Pruebas aprobadas y evidencia

| Nombre de prueba | Capa responsable |
|---|---|
| `rawMaterialForm_requiresBaseUnitOnCreate` | Componente del formulario |
| `fetchRawMaterialFormCatalog_excludesInactiveOrDeletedUnits` | Repositorio de catÃ¡logo |
| `createRawMaterial_rejectsMissingOrInvalidUnitWithoutInsert` | AcciÃ³n/servidor |
| `updateRawMaterial_omitsUnitFieldWhenNotSubmitted` | AcciÃ³n/servidor |
| `rawMaterialCatalogEdit_preservesLegacyNullUnitWithOperationalReferences` | IntegraciÃ³n de base de datos/Supabase |
| `rawMaterialUnitChange_rejectsLotReferenceAndPreservesWholeRow` | IntegraciÃ³n de base de datos/Supabase |
| `rawMaterialUnitChange_rejectsPolymorphicReferencesByTypeAndPreservesWholeRow` | IntegraciÃ³n de base de datos/Supabase |
| `rawMaterialUnitChange_rejectsProcurementAndReceiptReferencesAndPreservesWholeRow` | IntegraciÃ³n de base de datos/Supabase |
| `rawMaterialUnitChange_rejectsRecipeAndProductionReferencesAndPreservesWholeRow` | IntegraciÃ³n de base de datos/Supabase |
| `rawMaterialUnitChange_preservesEntireRowWhenRejected` | IntegraciÃ³n de base de datos/Supabase |
| `rawMaterialUnitChange_allowsValidUnitWhenUnreferenced` | IntegraciÃ³n de base de datos/Supabase |
| `rawMaterialUnitChangeAndReferenceCreation_areSerialized` | IntegraciÃ³n concurrente de base de datos; validaciÃ³n manual en dos sesiones SQL de Supabase si no hay runner concurrente disponible |
| `rawMaterialEdit_preservesLegacyNullUnitUnlessExplicitlyChanged` | Recorrido manual de navegador |

Las pruebas de referencias se dividen en tres grupos; cada caso de relaciÃ³n intenta cambiar y quitar la unidad junto con otros campos, y verifica que la fila completa permanezca intacta. Los casos polimÃ³rficos usan el mismo `item_id` con el tipo correcto y con otro discriminador para probar ambos resultados.

| Grupo | Relaciones | Estado |
|---|---|---|
| 1. Lotes y referencias polimÃ³rficas | `raw_material_lots`; `inventory_movements`, `inventory_lots` e `inventory_reservations` con `item_type` correcto/incorrecto | Fixtures de las tres referencias polimÃ³rficas ejecutados manualmente tras instalar triggers; los tipos incorrectos con el mismo ID no bloquean. Concurrencia en `raw_material_lots` e `inventory_movements`: ambas direcciones observadas con dos sesiones; referencia primero rechazÃ³ el cambio con `23514`, unidad primero hizo esperar la referencia hasta el `COMMIT`. Los diez triggers quedaron verificados mediante catÃ¡logo de PostgreSQL. |
| 2. Compras y recepciÃ³n | `purchase_requisition_items`, `purchase_order_items`, `purchase_receipt_items` | Fixtures de requisiciÃ³n y orden de compra repetidos despuÃ©s de instalar triggers, sin error. El fixture de recepciÃ³n se enlazÃ³ a orden, renglÃ³n, lote y ubicaciÃ³n; sus relaciones obligatorias estÃ¡n protegidas por esos registros fuente. Concurrencia cubierta mediante el helper compartido probado en `raw_material_lots` e `inventory_movements`. |
| 3. Recetas y producciÃ³n | `recipe_items`, `production_order_items`, `production_lot_consumptions`, `production_lot_traceability`, `production_order_consumptions`, `production_material_consumption_operations`, `quality_inspections`, `quality_release_decisions` | Fixtures de recetas, renglones de producciÃ³n, consumos y trazabilidad ejecutados manualmente; los cuatro fixtures directos se repitieron tras instalar triggers, sin error. Las relaciones indirectas se verificaron por sus renglones y lotes fuente. La prueba de historial de Calidad pasÃ³. Concurrencia cubierta mediante el helper compartido probado en ambas clases de referencia, directa y polimÃ³rfica. |

La prueba de acciÃ³n `updateRawMaterial_omitsUnitFieldWhenNotSubmitted` comprueba el contenido del `UPDATE` simulado: cambia un campo de catÃ¡logo y omite `unit_of_measure_id`. No demuestra persistencia de `NULL`; `rawMaterialCatalogEdit_preservesLegacyNullUnitWithOperationalReferences` la verificarÃ¡ en la capa de base de datos.

La lista fue aprobada y ejecutada por ciclos TDD. Las pruebas locales del formulario, consulta de unidades, acciÃ³n y contrato pasan. Los scripts SQL se ejecutaron manualmente en Supabase de desarrollo y usan `ROLLBACK`, salvo los fixtures temporales creados para las carreras y el navegador. Las migraciones `20261105000000` a `20261107030000` se aplicaron manualmente en Supabase; se verificÃ³ la instalaciÃ³n de los diez triggers. Las dos carreras se observaron en sesiones SQL independientes para una referencia directa y una polimÃ³rfica. En navegador, editar la descripciÃ³n de un material heredado con unidad `NULL` y lote agotado fue exitoso; intentar asignar `kg` mostrÃ³ el rechazo y Supabase confirmÃ³ que descripciÃ³n, unidad, saldos y lote no cambiaron. La prueba `raw_material_unit_change_without_references.sql` pasÃ³. Los registros persistentes de prueba se retiraron de Supabase. Los scripts SQL quedaron conectados a `db:verify`; CI aprobÃ³ en el PR #123.

### Fuera de alcance

- AsignaciÃ³n masiva o automÃ¡tica de unidades a registros existentes sin unidad.
- Asignar unidad a un registro heredado con referencias operativas; requiere decisiÃ³n posterior.
- Unidades de compra, presentaciones y conversiones entre unidades.
- Cambios a unidades base de productos o recetas.
- ReorganizaciÃ³n de mÃ³dulos o ubicaciÃ³n de archivos.


## BD-01 completada: diferir la jerarquÃ­a de organizaciÃ³n y planta

### Alcance y evidencia

- OperaciÃ³n de esta versiÃ³n: una organizaciÃ³n CRUMAFOOD y una planta; no desarrollar administraciÃ³n de sucursales ni franquicias.
- La consulta remota de solo lectura confirmÃ³ `organizations` y `plants` ausentes; `warehouses` existe sin `tenant_id`, `plant_id`, restricciones ni Ã­ndices asociados.
- `warehouses`, `tenants`, `tenant_members` y la autorizaciÃ³n global `user_roles` se conservan.
- No se encontraron consumidores operativos de la jerarquÃ­a. El inventario de RLS, los tipos y las pruebas dedicadas sÃ­ la reflejaban.

### Cambio integrado y validado

- Conservar `20261002140000_add_operational_scope_hierarchy.sql` intacta.
- La sucesiÃ³n propuesta de ADR-0017 es parcial: preserva tenant tÃ©cnico y todas las reglas vigentes de autorizaciÃ³n (`user_roles` como autoridad efectiva); la activaciÃ³n futura de otros scopes permanece bloqueada.
- La correcciÃ³n `20261107080000` requiere que la migraciÃ³n histÃ³rica `20261002140000` haya corrido primero. No debe ejecutarse directamente en el remoto actual mientras falte el historial.
- CI en PR #125 aprobÃ³ la reconstrucciÃ³n desde cero, SQL/RLS del estado final, autorizaciÃ³n y almacenes, y la comprobaciÃ³n de tipos generados; build y Storybook tambiÃ©n pasaron.
- La validaciÃ³n aislada reprodujo el error transaccional y cubriÃ³ cinco escenarios de retiro/rechazo y rollback ante fallo tardÃ­o de DDL. Los tipos completos se recuperaron del artefacto generado por CI, sin ediciÃ³n manual.
- PR #125 quedÃ³ fusionado en `72d21639`. No se ejecutaron `migration repair` ni `db push` en Supabase activo.
- La migraciÃ³n `20261107080000_defer_operational_hierarchy.sql` bloquea las relaciones, aborta si encuentra filas/asignaciones y elimina solo las tablas, columnas, constraints, Ã­ndices y polÃ­ticas de la jerarquÃ­a. No usa `CASCADE`.
- La prueba `operational_scope_deferred.sql` comprueba el esquema final y que se conservan almacenes, tenants, membresÃ­as y `user_roles`; `db:verify` la ejecuta despuÃ©s de la reconstrucciÃ³n.
- ADR-0018 es una propuesta sucesora de ADR-0017, no una decisiÃ³n arquitectÃ³nica aceptada.

### Pendientes independientes

- ADR-0018 permanece Propuesto; su aceptaciÃ³n no se registra automÃ¡ticamente por la fusiÃ³n del PR.
- La reparaciÃ³n del historial remoto y el `db push` siguen pendientes de autorizaciÃ³n independiente.

## WH-01 completada: recuperar la lista mÃ³vil de recepciÃ³n

El propietario es Warehouse. `getReceivingOrders()` consultaba columnas inexistentes (`supplier_name`, `total_items`, `received_items`) y filtraba estados heredados (`pending`, `partial`) en vez de los estados vigentes de compras (`released`, `partially_received`).

La lista ahora usa la consulta Supabase tipada, la relaciÃ³n de proveedor, excluye Ã³rdenes eliminadas y filtra los dos estados que admiten recepciÃ³n. Las tarjetas enlazan al detalle. Se retirÃ³ de la tarjeta el bloque basado en contadores no disponibles; los contadores del detalle permanecen sin cambios y como hallazgo separado.

Pruebas automatizadas: 3 nuevas pruebas para la orden parcial de prueba, su enlace y el detalle con 25 kg recibidos/25 kg pendientes; 5 pruebas existentes de recepciÃ³n aprobadas. Typecheck y ESLint enfocado aprobados.

VerificaciÃ³n manual en desarrollo: `/mobile/receiving` mostrÃ³ `PO-20261109-8B53C4` (Antojos to go, parcialmente recibida); al abrirla, el detalle mostrÃ³ 50 kg esperados, 25 kg recibidos y 25 kg pendientes. Se observaron tambiÃ©n `Avance 0 / 1`, `Partidas recibidas 0` y `Pendientes 1`; su interpretaciÃ³n no se incluyÃ³ en WH-01.

## Recetas #3 activa: definir recetas de masa y productos finales

### Historia propuesta

Como administrador autorizado, quiero definir recetas de cada producto intermedio y producto final con sus ingredientes, cantidades y rendimiento esperado, para establecer las fÃ³rmulas estÃ¡ndar de producciÃ³n.

**Propietario: Production**, conforme a `docs/architecture/business-core.md` (recetas, rendimiento, Ã³rdenes y consumos). Los productos y sus unidades base siguen siendo datos de Catalog.

### Modelo actual y cambio mÃ­nimo propuesto

- `recipes` ya asocia una fÃ³rmula con su producto de salida (`product_id`) y guarda `yield_quantity` y `unit_of_measure_id`. Cada variedad de masa serÃ¡ un producto de catÃ¡logo distinto con su propia receta; la fÃ³rmula de la masa actual tendrÃ¡ unidad kg y rendimiento estÃ¡ndar 2.
- `products` ya incluye `unit_of_measure_id`; no hace falta agregar otra unidad al producto ni una tabla de empaques.
- FÃ³rmula real confirmada por el usuario para el lote estÃ¡ndar de masa: **530 g de agua, 30 g de sal, 30 g de azÃºcar, 180 g de margarina y 1,230 g de harina de trigo**, total **2,000 g = 2 kg**. Para este conjunto de ingredientes pesados, se acordÃ³ usar **kg como unidad base comÃºn**; en receta equivale a 0.53 kg de agua, 0.03 kg de sal, 0.03 kg de azÃºcar, 0.18 kg de margarina y 1.23 kg de harina. El recorrido de navegador en desarrollo mostrÃ³ las cinco materias primas activas con unidad kg.
- Al preparar el recorrido, el catÃ¡logo mostrÃ³ 30 kg de Harina de trigo con costo promedio $28.17/kg. Agua, Sal, AzÃºcar y Margarina quedaron con stock y costo cero; el stock inicial fÃ­sico sigue fuera de esta historia.
- TequeÃ±o Party de queso: el usuario indicÃ³ aproximadamente **1 kg de queso por lote de 100 piezas**, ademÃ¡s de 2 kg de la masa estÃ¡ndar. El usuario creÃ³ **Queso cheddar fuerte** como materia prima activa en kg, con stock y costos en cero.
- PreparaciÃ³n manual en navegador: se creÃ³ el producto activo `Masa estÃ¡ndar` (`PRD-MASA-ESTA`, slug `masa-estandar`) sin categorÃ­a ni familia. Su unidad base quedÃ³ confirmada como kg; su Kardex muestra stock actual cero y ninguna fila de movimientos.
- El producto existente `TequeÃ±os Party Queso Crudos` (`TEQ-PARTY-QUESO-CRU`) conserva su identidad y se confirmÃ³ con unidad base pieza. Su Kardex muestra stock cero y ninguna fila de movimientos; el catÃ¡logo lo habÃ­a encontrado sin unidad ni receta antes de completar la unidad base.
- En el recorrido manual se creÃ³ y consultÃ³ `Receta Masa estÃ¡ndar CRUMAFOOD` (ID `523b7984-68a7-4b70-9691-c13305ab7ff3`), activa, asociada a `Masa estÃ¡ndar`, rendimiento **2 kg**, descripciÃ³n â€œFÃ³rmula estÃ¡ndar para un lote de 2 kgâ€. Sus cinco ingredientes quedaron registrados en la unidad base comÃºn kg.
- La ediciÃ³n/captura manual dejÃ³ los ingredientes de la receta de masa en kg: Agua **0.53**, AzÃºcar **0.03**, Sal **0.03**, Margarina **0.18** y Harina de trigo **1.23**; total **2.00 kg**, conforme a la fÃ³rmula confirmada.
- El navegador mostrÃ³ la receta activa `Receta TequeÃ±os Party Queso`, asociada al producto existente `TequeÃ±os Party Queso Crudos`, con rendimiento esperado **100 pza** y los ingredientes **2 kg de Masa estÃ¡ndar + 1 kg de Queso cheddar fuerte**.
- Cada tamaÃ±o y relleno es una combinaciÃ³n de producto final con receta propia. TequeÃ±os: tradicional/Party Ã— queso/pizza (pepperoni con queso)/chocolate. Empanadas: tradicional/minis Ã— queso/jamÃ³n con queso. La primera combinaciÃ³n validada es TequeÃ±o Party de queso; las demÃ¡s se cargarÃ¡n con sus fÃ³rmulas cuando se definan.
- Las recetas se podrÃ¡n ajustar en ingredientes, cantidades y rendimiento; el producto de salida de una receta no se reasigna. El cambio aplica a Ã³rdenes nuevas; las Ã³rdenes ya creadas conservan su plan capturado en `production_order_items`.
- `recipe_items` solo admite `raw_material_id` y `quantity`. No puede expresar que una receta final consume el producto intermedio masa.
- Cambio mÃ­nimo propuesto en BD: agregar a `recipe_items` una referencia nullable `product_id` a `products`; permitir `raw_material_id` nulo y exigir mediante restricciÃ³n que exactamente una referencia tenga valor. Un Ã­ndice Ãºnico parcial limita cada receta a una sola referencia de producto intermedio. La unidad del ingrediente producto es la unidad base de ese producto; la unidad de rendimiento de cada receta debe corresponder a la unidad base de su producto de salida.
- El formulario y la lectura de ingredientes distinguirÃ¡n materias primas de productos intermedios y mostrarÃ¡n su unidad. La validaciÃ³n permitirÃ¡ materias primas con existencia cero, verificarÃ¡ referencias y rechazarÃ¡ que una receta use su propio producto de salida.
- Hasta la historia #4, tanto la acciÃ³n de crear Ã³rdenes como la RPC `create_production_order_draft` rechazarÃ¡n recetas con ingredientes producto antes de escribir, con un mensaje claro. No se adaptan aÃºn creaciÃ³n de lotes, escalado, reparto, consumo ni rendimiento real.

### Criterios aprobados

- [ ] Dada una variedad intermedia, cuando se guarda su receta, entonces queda asociada a su producto propio, conserva ingredientes en unidades base y declara su rendimiento en la unidad base del producto. Para la masa actual, el rendimiento estÃ¡ndar es **2 kg**.
- [ ] Dada una receta final, cuando se guarda, entonces puede usar una sola variedad especÃ­fica de masa y materias primas adicionales, y declara el rendimiento esperado en la unidad base del producto final. Para validar la masa actual y TequeÃ±o Party de queso: **2 kg de masa + aproximadamente 1 kg de queso producen 100 piezas**; otras masas y productos pueden configurar sus propios rendimientos.
- [ ] Dado un ingrediente, cuando se guarda, entonces referencia exactamente una materia prima o un producto intermedio vÃ¡lido; se permite una materia prima sin stock, se rechaza que la receta use su propio producto de salida y las recetas solo de materias primas conservan su comportamiento. Mientras #4 no estÃ© disponible, una orden con ingrediente producto se rechaza en servidor/RPC sin crear escrituras y con un mensaje claro.
- [ ] Dada una receta guardada, cuando se editan sus ingredientes, cantidades o rendimiento, entonces se valida y consulta la nueva fÃ³rmula; la identidad del producto de salida permanece fija. Las Ã³rdenes ya creadas conservan su plan de ingredientes capturado, y las nuevas Ã³rdenes usan la fÃ³rmula actualizada.

### Pruebas aprobadas

| Caso | Capa |
|---|---|
| Guardar receta de masa con materias primas, unidad de salida kg y rendimiento 2 | Contrato/acciÃ³n y persistencia de Production |
| Guardar y consultar la receta de la masa actual (2 kg) y la de TequeÃ±os Party (2 kg de esa variedad, rendimiento esperado 100 piezas), con ingredientes, cantidades y unidades | Contrato, validaciÃ³n de referencias, persistencia y lectura de Production |
| Guardar materias primas en una receta aun cuando su stock sea cero | AcciÃ³n/repositorio y prueba de persistencia SQL |
| Rechazar una segunda variedad de masa en la misma receta y que una receta use su propio producto de salida | AcciÃ³n/repositorio, Ã­ndice Ãºnico y protecciÃ³n SQL |
| Rechazar renglÃ³n sin referencia, con referencia indisponible o con materia prima y producto simultÃ¡neos; preservar filas existentes | Contrato/acciÃ³n y restricciÃ³n SQL |
| Confirmar FK de producto, exclusividad de referencias y compatibilidad de filas histÃ³ricas solo con `raw_material_id` | SQL de migraciÃ³n sobre reconstrucciÃ³n limpia y datos existentes |
| Mostrar nombres y unidades correctos; conservar el rendimiento en unidad de salida y empaque fuera de la fÃ³rmula | Pruebas de formulario/lectura |
| Editar rendimiento e ingredientes, validar referencias, consultar fÃ³rmula actualizada y confirmar que Ã³rdenes existentes conservan su plan mientras nuevas Ã³rdenes usan la fÃ³rmula actual | Contrato/acciÃ³n, UI y SQL de ciclo de producciÃ³n |
| Rechazar receta con ingrediente producto antes de escribir desde la acciÃ³n y desde `create_production_order_draft`, con error claro; confirmar que recetas solo de materias primas siguen creando Ã³rdenes | Prueba de acciÃ³n/repositorio y prueba SQL/RPC con rollback |
| Repetir pruebas actuales de recetas con materias primas y `production_order_lifecycle` | RegresiÃ³n focal |

### Fuera de alcance y dependencias

- Crear lotes de masa, compartir un mismo lote entre Ã³rdenes, escalado desde rendimiento, asignaciÃ³n/consumo por orden, control de sobreconsumo y registro de salidas reales: historia #4, Ã³rdenes de producciÃ³n.
- Reponer inventario a partir de una orden parcial, registrar mermas o modificar stock desde la receta.
- Crear gestiÃ³n de empaques, empaques de tequeÃ±os o equivalencias distintas de las confirmadas arriba.
- Activar recetas nuevas en las Ã³rdenes actuales antes de implementar y validar el consumo de ingredientes producto en la historia #4.

Prioridad **P1**. La historia #3 y estos criterios/pruebas estÃ¡n aprobados para implementaciÃ³n.

### Avance de implementaciÃ³n

- La captura y lectura de ingredientes ya contempla materias primas y una variedad intermedia, mostrando sus unidades. El servidor valida referencias activas, permite materias primas con stock cero, limita a una variedad de masa por receta y rechaza el producto de salida como ingrediente.
- La migraciÃ³n `20261109000000_add_intermediate_recipe_ingredients.sql` se aplicÃ³ a Supabase de desarrollo `poglpqvmbrfcvtuspvtx`, tras confirmar que el simulacro listaba Ãºnicamente esa versiÃ³n. El historial registra la versiÃ³n.
- Consulta remota: `recipe_items.product_id` es UUID; `raw_material_id` acepta NULL; el FK, check de exactamente una referencia, dos Ã­ndices parciales y ambos triggers estÃ¡n presentes y habilitados. Las funciones trigger son `SECURITY INVOKER` y mantienen `search_path` vacÃ­o.
- `production_order_lifecycle.sql` se ejecutÃ³ manualmente en desarrollo. PersistiÃ³ y consultÃ³ fixtures sintÃ©ticos de una receta intermedia (rendimiento 2 kg, materia prima en cantidad 1.25 con stock cero) y una receta final (2 kg de esa masa, rendimiento 100 piezas); confirmÃ³ que los renglones almacenados referencian exactamente una materia prima o producto; rechazÃ³ referencias ausentes o simultÃ¡neas, el producto de salida como ingrediente, una segunda masa y la creaciÃ³n de una orden con ingrediente intermedio, sin dejar escrituras parciales. El archivo terminÃ³ con `ROLLBACK`; una consulta posterior confirmÃ³ cero fixtures persistidos.
- La primera ejecuciÃ³n de CI en el PR #130 revelÃ³ que, en la reconstrucciÃ³n limpia, insertar en `auth.users` no garantiza el perfil requerido por `production_order_lifecycle_operations.performed_by`. La prueba ahora prepara explÃ­citamente ambos perfiles de fixture, como las demÃ¡s pruebas SQL de producciÃ³n. El archivo aÃºn debe repetirse en CI despuÃ©s de este correctivo.
- Tipos regenerados desde el esquema remoto y revisiÃ³n del diff: solo cambiÃ³ el contrato de `recipe_items`, las relaciones nuevas del FK a producto y el boilerplate del generador (marcador PostgREST y formato de aliases genÃ©ricos). No hubo diferencias en otras tablas, funciones o enums; el archivo generado no se editÃ³ manualmente.
- EdiciÃ³n implementada: nombre, descripciÃ³n, estado y rendimiento son editables; el contrato no recibe ni modifica producto de salida o unidad. Los renglones existentes se pueden actualizar y eliminar, con autorizaciÃ³n, validaciÃ³n de referencias y alcance por `recipe_id`.
- La pantalla de la orden ahora lee `production_order_items.planned_quantity`, la cantidad capturada al crearla, en lugar de recalcular desde la receta vigente. El SQL de ciclo incluye una comprobaciÃ³n de que las Ã³rdenes existentes conservan el plan y las nuevas usan la receta editada.
- En el worktree aislado desde `origin/main`: 52 pruebas focales de recetas aprobadas, 80 de Ã³rdenes de producciÃ³n y 4 de formularios; typecheck y lint completo aprobados. La primera ejecuciÃ³n de Ã³rdenes detectÃ³ un cast innecesario; se cambiÃ³ a la selecciÃ³n tipada de `product_id` y la suite completa pasÃ³ al repetirla.
- La inspecciÃ³n del snapshot revelÃ³ que RLS estaba activo en `production_order_items` sin polÃ­tica de lectura. Se aplicÃ³ `20261110000000_allow_admin_read_production_order_items.sql` en Supabase de desarrollo `poglpqvmbrfcvtuspvtx`; el historial registra la versiÃ³n. La polÃ­tica concede lectura solo a `authenticated` cuando `public.is_admin(auth.uid())` es verdadero.
- `production_order_lifecycle.sql` pasÃ³ completo en desarrollo con la cobertura de snapshot antes/despuÃ©s de editar receta y lectura RLS admin/no-admin. El script terminÃ³ con `ROLLBACK`; una consulta de solo lectura confirmÃ³ cero productos fixture, cero operaciones de ciclo persistentes y la polÃ­tica instalada.
- El primer intento en navegador para crear una orden con `Receta TequeÃ±os Party Queso` mostrÃ³ el error genÃ©rico (referencia `539991539`). Tras tipar esa condiciÃ³n de negocio y mostrarla en el formulario, se repitiÃ³ el recorrido: apareciÃ³ â€œLas Ã³rdenes de producciÃ³n todavÃ­a no admiten productos intermedios como ingredientes.â€ La consulta de solo lectura a `production_orders` por las notas de ambos intentos (`PRUEBA-BLOQUEO-MASA-20261111` y `PRUEBA-BLOQUEO-MASA-20261111-2`) devolviÃ³ cero filas. La primera consulta incluyÃ³ por error una columna `status` inexistente y se corrigiÃ³ retirÃ¡ndola; no modificÃ³ datos.
- VerificaciÃ³n local adicional de la correcciÃ³n del rechazo: 11 pruebas en 2 archivos aprobadas, incluyendo la presentaciÃ³n del mensaje en el formulario; typecheck y ESLint focal aprobados.
- En la primera ejecuciÃ³n CI #4195, Storybook pasÃ³; el build completÃ³ typecheck y lint, pero la prueba estÃ¡tica del inventario RLS fallÃ³ porque esperaba 210 polÃ­ticas y la nueva polÃ­tica administrativa de lectura de `production_order_items` eleva el total a 211. Se actualizÃ³ el inventario a 211 (48 polÃ­ticas admin-only) y se aÃ±adiÃ³ una aserciÃ³n especÃ­fica para la polÃ­tica nueva. La prueba focal del inventario pasa localmente.
- En la ejecuciÃ³n CI #4196, `production_order_lifecycle.sql` y las verificaciones previas de `db:verify` pasaron tras aÃ±adir perfiles explÃ­citos a los fixtures. El check real `db:types:check` sÃ­ se ejecutÃ³ y fallÃ³ porque el archivo versionado conservaba boilerplate y formato de aliases de una generaciÃ³n anterior.
- Para evitar editar tipos a mano, CI #4197 adjuntÃ³ un artefacto diagnÃ³stico con `database.generated.ts` producido por `pnpm db:types:generate`; se recuperÃ³ ese archivo completo. El diff contiene solo el metadato PostgREST y el formato de aliases del generador, sin cambios de otras relaciones o contratos de tabla; ahora se versiona el resultado generado, no una ediciÃ³n manual.
- CI #4198 aprobÃ³ el commit final: reconstrucciÃ³n limpia, `db:verify` completo (incluidos SQL/RLS y `db:types:check`), typecheck, lint, pruebas, build y Storybook. El recorrido de navegador del rechazo de la orden con producto intermedio quedÃ³ aprobado y se confirmÃ³ que no creÃ³ Ã³rdenes. El recorrido de recetas reales de masa y TequeÃ±o Party de queso tambiÃ©n se realizÃ³; los valores del fixture SQL son sintÃ©ticos y no representan la fÃ³rmula real de CRUMAFOOD.
- VerificaciÃ³n local despuÃ©s de los correctivos: 51 pruebas focales en 5 archivos, typecheck, lint y `git diff --check` aprobados; se incorporÃ³ el archivo generado completo desde CI. No se pudo reconstruir Supabase en este entorno porque Docker Desktop no estaba disponible; la reconstrucciÃ³n y la prueba SQL se validaron en CI #4198.

## Historia #4: Ã³rdenes de producciÃ³n

**Estado:** activa; criterios aprobados para implementaciÃ³n. **Propietario:** Production. Inventory conserva saldos, apartados y movimientos; Quality libera lotes. Depende de REC-03, completada.

### Criterios de aceptaciÃ³n

1. La orden estima ingredientes como cantidad de receta multiplicada por piezas planeadas y dividida por el rendimiento esperado. Ejemplo: 50 piezas Party de una receta de 100 piezas y 2 kg de masa estiman 1 kg. La planificaciÃ³n no aparta stock.
2. Al iniciar, el operador selecciona uno o varios lotes liberados de la misma variedad y pesa lo retirado de cada uno. Inventory aparta esas cantidades de manera atÃ³mica; Ã³rdenes concurrentes no pueden apartar mÃ¡s de lo disponible.
3. Al cerrar, se registran las piezas reales y el sobrante pesado por lote. Consumo = masa retirada âˆ’ sobrante. El sobrante permanece fuera del disponible hasta un Ãºnico destino: incorporarlo a la siguiente preparaciÃ³n de la misma variedad o registrarlo como merma. Todo sobrante debe resolverse al cierre del dÃ­a, con origen conservado.

### Prueba de aceptaciÃ³n acordada

Planear 50 piezas; retirar 1,050 g de dos lotes; cerrar con 48 piezas reales, 150 g de sobrante pesado y 900 g de consumo calculado por diferencia. Incorporar los 150 g una sola vez a la receta estÃ¡ndar de 2 kg, que mantiene sus cantidades habituales de ingredientes. Registrar por separado el sobrante incorporado y el peso real medido; 2.15 kg es esperado, no un valor impuesto. Verificar que el sobrante solo se cuente una vez en Inventory y que el nuevo lote quede disponible Ãºnicamente despuÃ©s de Calidad.

### Plan de implementaciÃ³n y pruebas

1. **Escalado del plan:** prueba SQL de la RPC con rendimiento distinto de 1 (50 de 100 piezas y receta de 2 kg â†’ 1 kg planeado); aÃ±adir unitarias focales solo si protegen una regla reutilizada.
2. **Lote y apartado al inicio:** pruebas SQL de lotes liberados de variedad coincidente, selecciÃ³n de varios lotes, cantidades pesadas, disponibilidad concurrente, rechazo atÃ³mico e idempotencia.
3. **Cierre por diferencia:** registrar peso retirado, sobrante separado por lote, consumo calculado y piezas reales; verificar que los movimientos y saldos de Inventory concilien.
4. **Destino Ãºnico del sobrante:** probar espera fuera del saldo disponible, incorporaciÃ³n a nueva preparaciÃ³n (origen trazable, suma Ãºnica y peso real del lote), descarte como merma, rechazo de segundo destino y resoluciÃ³n al cierre del dÃ­a.
5. **Compatibilidad y revisiÃ³n:** mantener recetas solo de materias primas, cuarentena/liberaciÃ³n de Calidad y regresiÃ³n del ciclo de Ã³rdenes; actualizar tipos generados si cambia el esquema.

La prueba automatizada cubre como aceptaciÃ³n los 1,050 g retirados, 900 g consumidos, 150 g sobrantes y 48 piezas reales. Pruebas SQL transaccionales incluyen concurrencia; la reconstrucciÃ³n limpia y el recorrido de navegador se documentarÃ¡n por separado.

### Fuera de esta primera entrega

Repartir producto terminado por preparaciÃ³n y condiciÃ³n de almacenamiento, transferir saldos a congelado y limitar envÃ­os forÃ¡neos por ruta quedan para una entrega posterior, segÃºn el requisito diferido de `pendientes.md`. No se implementan empaques ni se cambian recetas histÃ³ricas.

### Primer ciclo TDD

Probar primero que la planificaciÃ³n divide las cantidades de ingredientes por el rendimiento de la receta. La prueba debe mostrar que 50 piezas de una receta Party de 100, cuya fÃ³rmula usa 2 kg de masa, generan 1 kg planeado; mantener autorizaciÃ³n y validaciÃ³n de existencias.

**Avance del ciclo 1:** se aÃ±adiÃ³ la prueba unitaria del cÃ¡lculo y reprodujo el defecto (`100` en vez de `1`); tras el cambio, las 14 pruebas de `production-order-contract.test.ts` pasan. La validaciÃ³n de stock en servidor ya lee `recipes.yield_quantity` y aplica la misma proporciÃ³n. Se aÃ±adiÃ³ una regresiÃ³n SQL que comprueba que `create_production_order_draft` persista 1 kg planeado y una migraciÃ³n nueva que actualiza esa RPC; no se modificÃ³ el historial. Typecheck, ESLint focal y `git diff --check` locales pasan. El job database de CI #4203 reconstruyÃ³ la base, aplicÃ³ `20261111000000_scale_production_order_plan.sql` y ejecutÃ³ `production_order_lifecycle.sql` (23 pruebas aprobadas); `db:verify` concluyÃ³ exitosamente. El job build detectÃ³ que el inventario estÃ¡tico de guardas de autorizaciÃ³n pasa de 46 a 47 por esta nueva definiciÃ³n protegida; se actualizÃ³ la expectativa a 47. CI #4204 aprobÃ³ los jobs build, database y storybook sobre el commit 3650402c; el SQL se volviÃ³ a ejecutar en reconstrucciÃ³n limpia y `db:verify` pasÃ³.
### Segundo ciclo TDD: apartado de masa por lote al iniciar

CI #4205 aprobÃ³ el primer ciclo sobre `d3e72b53` (jobs database, build y Storybook); el escalado por rendimiento queda validado.

El snapshot de `production_order_items` ahora contempla el `product_id` de la variedad intermedia. Crear y liberar el borrador no aparta masa; al iniciar, la pantalla permite pesar kg por cada lote liberado de esa variedad. La acciÃ³n de servidor envÃ­a la selecciÃ³n a una RPC de Inventory.

La migraciÃ³n `20261112000000_reserve_intermediate_product_lots_on_start.sql` agrega la referencia exclusiva de ingrediente, el registro por lote de peso apartado y la protecciÃ³n para que una transiciÃ³n directa a `in_progress` no omita la reserva. La RPC bloquea los lotes en orden determinista, verifica variedad, estado/calidad y saldo, descuenta `product_lots.quantity`, registra el peso exacto a cuatro decimales y transiciona la orden en la misma transacciÃ³n. Esa cantidad no se escribe en `inventory_movements`, cuya columna `quantity` es entera; el registro nuevo conserva los kg y el origen exactos sin redondear gramos.

La prueba SQL del ciclo de vida cubre planificaciÃ³n de 50 piezas con 1 kg estimado, espera sin apartado, rechazo de inicio sin lote, selecciÃ³n de dos lotes (0.60 + 0.45 kg), saldo restante por lote y reintento idempotente. El nuevo script `run-production-order-mass-reservation-concurrency.sh`, conectado a `db:verify`, inicia dos sesiones PostgreSQL contra un lote con 1.5 kg: ambas solicitan 1 kg; una conserva el bloqueo mientras la otra espera. Debe ganar una sola orden y la rechazada debe permanecer liberada, sin reserva ni escritura parcial.

**ValidaciÃ³n local del ciclo 2:** 22 pruebas focales aprobadas; typecheck, ESLint focal y `git diff --check` aprobados. El entorno local no tiene Docker daemon, por lo que la base y SQL se validaron en CI.

La primera ejecuciÃ³n del ciclo 2, CI #4206, detectÃ³ que el tipo generado debÃ­a actualizarse, un error de alias en la agregaciÃ³n SQL y expectativas estÃ¡ticas antiguas del comando de pruebas. CI #4207 confirmÃ³ el error de alias en `production_order_lifecycle.sql` y detectÃ³ casts temporales incompatibles con la comprobaciÃ³n de build. Se corrigiÃ³ el alias, se conectÃ³ el RPC a los tipos generados reales recuperados del artefacto de CI, y el flujo mÃ³vil FEFO se restringiÃ³ a ingredientes de materias primas; los productos intermedios se reservan por el ciclo de lotes y no se presentan como materiales FEFO.

**Ciclo 2 validado por CI #4208 sobre `0fdd3935`:** el job `database` reconstruyÃ³ Supabase desde cero y aplicÃ³ `20261112000000_reserve_intermediate_product_lots_on_start.sql`; `production_order_lifecycle.sql` pasÃ³; `run-production-order-mass-reservation-concurrency.sh` ejecutÃ³ dos sesiones PostgreSQL simultÃ¡neas contra el mismo lote (una apartÃ³ el kg y la otra fue rechazada por saldo insuficiente); `db:types:check` informÃ³ `DATABASE_TYPES_CURRENT=OK`. TambiÃ©n pasaron `build` (typecheck, lint, pruebas y build) y Storybook. Los tres jobs concluyeron en verde. El PR #132 permanece en borrador; no se ha fusionado.

### Tercer ciclo TDD: cierre con piezas reales y sobrante por lote

La RPC `complete_production_order_with_mass_lot_yield` cierra de forma atÃ³mica las reservas de masa, crea una salida pendiente de Calidad con las piezas reales y registra por lote `consumed_quantity = reserved_quantity - surplus_quantity` y `surplus_quantity`. El excedente queda fuera de `product_lots.quantity` y pendiente de destino. El formulario lista cada lote apartado y captura su sobrante pesado; la acciÃ³n conserva autorizaciÃ³n, distingue la receta con producto intermedio y delega el cierre a la RPC tipada. La vÃ­a existente para Ã³rdenes solo con materias primas permanece igual.

La regresiÃ³n SQL planea 50 piezas, retira 0.7000 kg y 0.3500 kg de dos lotes, y cierra con 48 piezas, 0.1000 kg y 0.0500 kg de sobrante: verifica consumos de 0.6000 kg y 0.3000 kg, 0.1500 kg pendiente fuera del disponible y una Ãºnica salida `pending` en Calidad. TambiÃ©n intenta cerrar con sobrante mayor que el retiro y comprueba rechazo especÃ­fico, sin cambios en orden, salida o reservas; luego repite el cierre vÃ¡lido con la misma llave y verifica que no duplica registros.

**Ejecuciones CI del ciclo 3:** CI #4210 sobre `8419fe11` detectÃ³ que la aserciÃ³n de atomicidad esperaba `produced_quantity IS NULL`, aunque la RPC inicializa ese campo en cero; el inventario de seguridad tambiÃ©n debÃ­a contar la nueva guarda `is_admin`. Se corrigieron ambas expectativas y se recuperÃ³ `database.generated.ts` completo del artefacto generado por CI; su diff se limita a las dos columnas de cierre y la nueva RPC. CI #4211 reconstruyÃ³ la base y pasÃ³ build, pruebas y Storybook, pero la aserciÃ³n del sobrante excesivo identificÃ³ que la RPC comparaba el producto de salida del pedido con el producto intermedio de entrada. CI #4212 registrÃ³ ese diagnÃ³stico; se corrigiÃ³ la relaciÃ³n para vincular el ingrediente de `production_order_items` con el producto intermedio de `recipe_items`.

**Ciclo 3 validado por CI #4213 sobre `f4e594ea`:** el job `database` reconstruyÃ³ Supabase desde cero, aplicÃ³ la migraciÃ³n de cierre, ejecutÃ³ y aprobÃ³ `production_order_lifecycle.sql` y `db:types:check`. La regresiÃ³n confirmÃ³ el cierre de 50 piezas planeadas con 48 reales; consumos de 0.6000 kg y 0.3000 kg y sobrantes por lote de 0.1000 kg y 0.0500 kg; el rechazo por sobrante superior al peso retirado sin cambios parciales; una Ãºnica salida pendiente de Calidad despuÃ©s del reintento; y los 0.1500 kg de sobrante fuera del saldo disponible. TambiÃ©n pasaron build (typecheck, lint, pruebas y build) y Storybook. No se ha hecho un recorrido de navegador de este cierre. El PR #132 permanece en borrador.

**VerificaciÃ³n local tras las correcciones del ciclo 3:** 75 pruebas enfocadas en 8 archivos, typecheck, ESLint focal y `git diff --check` aprobados. CI #4213 aprobÃ³ el SQL y `db:types:check` en reconstrucciÃ³n limpia; CI #4214 volviÃ³ a aprobar el head documental `0ceef90a`. El PR #132 permanece en borrador.

**CorrecciÃ³n detectada en el recorrido manual:** el formulario permitiÃ³ registrar 48 piezas reales de 50 planeadas, con merma 0 y motivo de variaciÃ³n, pero la RPC rechazÃ³ el cierre porque la migraciÃ³n anterior exige que producciÃ³n mÃ¡s merma concilie exactamente con el plan. El usuario confirmÃ³ que las dos piezas son diferencia de rendimiento y no merma. La migraciÃ³n sucesora `20261115000000_allow_mass_lot_yield_variance.sql` permite esa diferencia con motivo obligatorio, conserva el rechazo de sobreproducciÃ³n con merma y no cambia las migraciones histÃ³ricas. La primera CI #4220 validÃ³ la migraciÃ³n y SQL en base limpia, y detectÃ³ una expectativa estÃ¡tica desactualizada (53 frente a 54 guardas de funciÃ³n); se corrigiÃ³ en el commit `393501b4`. **CI #4221 aprobÃ³**: reconstrucciÃ³n limpia, migraciÃ³n, `production_order_lifecycle.sql` (23 pruebas), tipos generados (`DATABASE_TYPES_CURRENT=OK`), build, pruebas y Storybook. **CI #4222 aprobÃ³ tambiÃ©n el commit documental `03cfbc53`.** Tras confirmar el proyecto enlazado y que `db push --dry-run` listaba solo esa versiÃ³n, se aplicÃ³ `20261115000000` en Supabase de desarrollo `poglpqvmbrfcvtuspvtx`; `migration list` la muestra aplicada. VerificaciÃ³n remota de solo lectura: la funciÃ³n permite el faltante justificado, exige motivo de variaciÃ³n, conserva `SECURITY DEFINER`, `search_path = ""` y ejecuciÃ³n de `authenticated` Ãºnicamente. El intento anterior revirtiÃ³ completo: la orden seguÃ­a en progreso, con dos reservas abiertas, cero salidas y cero piezas. DespuÃ©s de consumir el queso pendiente (0.5 kg), el recorrido manual cerrÃ³ la orden con 48 piezas, merma 0 y motivo de variaciÃ³n; la consulta remota confirmÃ³ consumo de 0.6000 kg y 0.3000 kg por lote, sobrantes de 0.1000 kg y 0.0500 kg pendientes de destino, y una salida de 48 piezas `pending` para Calidad.

La lista `/mobile/production` tambiÃ©n fallÃ³ con la referencia `2893903978` porque su servicio consultaba columnas antiguas de `production_orders`. Se conectÃ³ a la consulta tipada vigente y se adaptÃ³ el resumen de Ã³rdenes activas; la prueba de la lista y la consulta de producciÃ³n pasaron, y el navegador ya muestra la orden en producciÃ³n. La tarjeta todavÃ­a etiqueta el rendimiento de Masa estÃ¡ndar como â€œunidadesâ€ en vez de kg; no se cambiÃ³ ese texto durante esta correcciÃ³n.

### Cuarto ciclo TDD: destino del sobrante por lote

El sobrante debe permanecer fuera del saldo disponible hasta que el jefe de producciÃ³n elija un destino. La decisiÃ³n se registra una sola vez por sobrante: merma, o incorporaciÃ³n a una orden posterior cuya receta produzca la misma variedad. Al completar esa preparaciÃ³n, la salida debe conservar el peso real medido y enlazar el nuevo lote liberado por Calidad con cada lote de origen del sobrante incorporado. La preparaciÃ³n estÃ¡ndar conserva las cantidades de ingredientes de su receta; el sobrante se suma por separado al peso esperado.

El repositorio no tiene un proceso de cierre de turno/dÃ­a. La primera implementaciÃ³n harÃ¡ visibles los sobrantes sin resolver y sus destinos en ProducciÃ³n; no inventarÃ¡ un mÃ³dulo de cierre diario. La operaciÃ³n deberÃ¡ poder comprobar que el listado de pendientes estÃ¡ vacÃ­o al terminar la jornada.

**Ciclo 4 implementado, pendiente de CI:** cada sobrante cerrado puede recibir un Ãºnico destino. La merma requiere motivo; la reutilizaciÃ³n se asigna al iniciar una orden liberada de la misma variedad. La preparaciÃ³n mantiene los ingredientes estÃ¡ndar de su receta, registra el peso real por separado y deja la salida en cuarentena. Al liberar Calidad, el peso real pasa una sola vez al lote disponible y al movimiento de inventario, y las referencias de los sobrantes reutilizados se enlazan al lote nuevo.

La pantalla de inicio de ProducciÃ³n muestra los sobrantes aÃºn sin destino; el detalle de la orden de masa permite iniciar una preparaciÃ³n con sobrantes de esa misma variedad o descartarlos como merma. La pantalla de Calidad identifica el peso real de una salida de masa. No hay un cierre diario en el sistema; verificar que la lista de sobrantes pendientes quede vacÃ­a al final de la jornada es el control operativo vigente.

La regresiÃ³n `production_order_lifecycle.sql` cubre los dos sobrantes del ciclo anterior (100 g y 50 g), su reutilizaciÃ³n conjunta en una nueva preparaciÃ³n, rechazo de variedad distinta y de un segundo destino, merma con motivo, idempotencia del cierre y peso medido de 2.15 kg. TambiÃ©n verifica que el sobrante quede fuera del disponible hasta Calidad y que al liberar se cree un lote/movimiento de 2.15 kg con trazabilidad hacia ambos orÃ­genes. `finished_product_quality_release.sql` ejercita la RPC real de liberaciÃ³n de Calidad para ese peso. `function_security.sql` ahora comprueba permisos, `SECURITY DEFINER` y `search_path` de las nuevas RPC y funciones de trigger.

**VerificaciÃ³n del ciclo 4:** 16 pruebas unitarias focales, ESLint focal, typecheck y `git diff --check` aprobados localmente tras incorporar el archivo completo de tipos producido por CI. CI #4216 reconstruyÃ³ la base desde cero y aplicÃ³ la migraciÃ³n; `db:lint`, `function_security.sql`, `production_order_lifecycle.sql` (incluida reutilizaciÃ³n, merma y peso medido), `finished_product_quality_release.sql` y las pruebas de consistencia de migraciones pasaron. `db:types:check` identificÃ³ que faltaba versionar el esquema generado; se recuperÃ³ intacto del artefacto de CI. CI #4217 aprobÃ³ typecheck, lint y Storybook, y detectÃ³ dos expectativas estÃ¡ticas desactualizadas; se ajustaron sus conteos RLS y la prueba de escrituras fragmentadas para permitir las lecturas de validaciÃ³n existentes sin admitir escrituras directas. Las nueve pruebas corregidas pasaron localmente. **CI #4218 aprobÃ³ el commit `587e2cdd`:** `database` pasÃ³ reconstrucciÃ³n limpia, migraciÃ³n, SQL de seguridad/ciclo/Calidad y `db:types:check`; `build` …21486 tokens truncated…iciÃ³n fÃ­sica. El esquema no guarda condiciÃ³n ni clase de destino. Las ubicaciones preexistentes no se clasificarÃ¡n por nombre; permanecerÃ¡n sin asignar hasta que un administrador las configure expresamente.
- **Calidad/preparaciones:** `release_prepared_ingredient_quality_lot` ya conserva cantidad y valor durante cuarentena y suma el saldo al liberar. Actualmente permite elegir `dry` o `refrigerated` y cualquier ubicaciÃ³n activa; falta aplicar la especificaciÃ³n del material, limitar opciones compatibles y mantener condiciÃ³n fija. PreparaciÃ³n de ingredientes ya identifica lotes de origen, pero todavÃ­a no presenta el destino habitual configurado en solo lectura.
- **Traslados:** no se encontrÃ³ una operaciÃ³n de traslado de lote de materia prima que cambie ubicaciÃ³n con autorizaciÃ³n y trazabilidad. Los movimientos genÃ©ricos y la ediciÃ³n de una ubicaciÃ³n no la sustituyen; hace falta una operaciÃ³n autorizada por administrador que conserve saldo/valor y no cambie el estado de retenciÃ³n.
- **Producto terminado:** `/lots/storage-conditions` y sus RPC existentes apartan, confirman y resuelven congelaciones por lote, y las condiciones afectan reservas/picking. No se encontrÃ³ el cierre de jornada que marque el saldo no congelado de una presentaciÃ³n congelada como pendiente y aparte.
- **Empaque:** compras admite unidad base o paquete cerrado y recepciÃ³n convierte presentaciÃ³n a unidad base. No se encontrÃ³ un flujo de inventario que descuente bolsas/separadores al empacar pedidos. Ese caso queda como historia #9 pendiente en `pendientes.md`; no se incorpora a #8.

### DistribuciÃ³n fÃ­sica y alcance por ciclos

El refrigerador distingue ubicaciones de materia prima refrigerada y de semielaborados refrigerados. El congelador queda exclusivo para producto terminado, incluidos los discos y masas que tengan presentaciÃ³n destinada a congelaciÃ³n. Los empaques ocupan estantes propios y los quÃ­micos otra Ã¡rea separada. La condiciÃ³n y destino habitual se configuran explÃ­citamente por material o preparaciÃ³n, sin inferencias desde nombre/cÃ³digo de ubicaciÃ³n. El queso rallado tiene condiciÃ³n refrigerada fija; jamÃ³n rallado tambiÃ©n. La vida Ãºtil interna de ambos sigue pendiente de definiciÃ³n por Calidad.

El primer ciclo valida queso rallado: el servidor rechaza una ubicaciÃ³n seca y una refrigerada de materias primas; acepta una ubicaciÃ³n refrigerada de semielaborados tras una inspecciÃ³n aprobada y con la caducidad interna indicada por Calidad. La aceptaciÃ³n conserva el flujo vigente de liberaciÃ³n sin aÃ±adir otro movimiento de recepciÃ³n. El lote de prueba `CHEESE-GRATED-afce1ac796234228bb205d9b731bee83` permanece pendiente de retenciÃ³n y correcciÃ³n trazable. Puede trasladarse solo por operaciÃ³n autorizada y permanece fuera de disponibilidad; el traslado no lo libera. Calidad debe registrar una decisiÃ³n separada para liberarlo.

Los ciclos posteriores cubren destinos automÃ¡ticos en PreparaciÃ³n, traslado autorizado por administrador y cierre de jornada. Discos, tequeÃ±os, empanadas y masas terminadas destinadas a congelaciÃ³n pueden permanecer refrigerados durante el dÃ­a; el saldo aÃºn refrigerado al cierre se registra pendiente, conserva ubicaciÃ³n/condiciÃ³n reales y queda fuera de reservas/picking. Se permite cerrar la jornada mostrando la incidencia. ProducciÃ³n y Calidad registran cantidad, destino, motivo, responsable y fecha. Solo se habilita como congelado disponible tras confirmar el final del proceso, o se registra una merma trazable.

#### ActualizaciÃ³n aprobada: congelaciÃ³n directa y espera refrigerada dedicada

Al finalizar un lote, Calidad puede liberarlo directamente a congelaciÃ³n en proceso o a la ubicaciÃ³n refrigerada de espera cuando el equipo aÃºn no estÃ© disponible. La ubicaciÃ³n real se denomina **Producto terminado refrigerado â€” espera de congelaciÃ³n**; comparte el refrigerador fÃ­sico con semielaborados, pero su clase es producto terminado/refrigerado y el administrador la identificarÃ¡ fÃ­sicamente. Las piezas en espera y en proceso quedan fuera de reservas y picking. Iniciar congelaciÃ³n tras espera mueve saldo entre ubicaciones y al estado en proceso sin perder el lote de armado; confirmar el final habilita Ãºnicamente las piezas terminadas como congeladas disponibles. Al cierre, los saldos refrigerados o en proceso pendientes aparecen como incidencia y requieren decisiÃ³n explÃ­cita; una merma autorizada conserva cantidad, motivo, responsable, fecha y origen.

Pruebas aÃ±adidas al alcance: ambas rutas desde liberaciÃ³n, saldos por ubicaciÃ³n y estado, inicio desde espera, finalizaciÃ³n y merma, trazabilidad al lote/orden, exclusiÃ³n de ATP/picking, rechazo de ubicaciones incompatibles, cierre con incidencias y reintentos sin movimientos duplicados. La ubicaciÃ³n dedicada se crea explÃ­citamente con uso `finished_product` y condiciÃ³n `refrigerated`, sin deducir su polÃ­tica por nombre. El almacÃ©n fÃ­sico se comparte; las ubicaciones lÃ³gicas se mantienen diferenciadas.

**ImplementaciÃ³n del ciclo en progreso:** la migraciÃ³n `20261206000000_route_finished_product_freezing_by_location.sql` crea `REF-PT-ESPERA-CONG` en la zona fÃ­sica `REFRIGERADOR`, clasificado como producto terminado/refrigerado, sin inventar pasillo o posiciÃ³n. Un trigger de liberaciÃ³n enruta atÃ³micamente el lote a espera refrigerada o a congelaciÃ³n en proceso segÃºn la ubicaciÃ³n compatible elegida. Los saldos conservan ubicaciÃ³n por espera, proceso y congelado; la espera y el proceso se descuentan del inventario disponible. La decisiÃ³n de espera puede iniciar congelaciÃ³n o registrar merma autorizada; la decisiÃ³n del proceso tambiÃ©n admite merma. Las operaciones conservan el lote de producciÃ³n y usan claves de idempotencia.

La pantalla de liberaciÃ³n solo ofrece ubicaciones activas clasificadas para producto terminado refrigerado/congelado y explica las dos rutas. `/lots/storage-conditions` muestra espera, proceso, saldo congelado y mermas por ubicaciÃ³n; las cantidades pendientes aparecen en la secciÃ³n de incidencias al cierre. Se conserva el flujo anterior para lotes histÃ³ricos no clasificados, mientras la nueva pantalla requiere ubicaciones explÃ­citamente configuradas. El congelador de producto terminado debe clasificarse por el administrador; no se infiere su clasificaciÃ³n a partir del nombre.

VerificaciÃ³n local ejecutada: `pnpm.cmd exec tsc --noEmit` pasÃ³; `pnpm.cmd run production:test:lots` pasÃ³ (11 archivos, 83 pruebas). La regresiÃ³n SQL en `finished_product_quality_release.sql` comprueba espera 9 â†’ proceso 5 y espera 4, merma de 4, ruta directa de 6, ubicaciÃ³n fÃ­sica, trazabilidad, ATP, picking e idempotencia. Docker no estÃ¡ disponible, por lo que esa regresiÃ³n y la reconstrucciÃ³n limpia quedan pendientes de CI. No se ha aplicado esta migraciÃ³n al Supabase remoto; el simulacro y autorizaciÃ³n serÃ¡n necesarios antes del recorrido de desarrollo.

### Pruebas propuestas para aprobaciÃ³n

1. En SQL, crear datos aislados y comprobar que queso rallado refrigerado rechaza tanto una ubicaciÃ³n seca como una ubicaciÃ³n refrigerada de materias primas sin cambiar saldo, valor, ubicaciÃ³n, liberaciÃ³n ni movimientos; aceptar una ubicaciÃ³n refrigerada de semielaborados tras inspecciÃ³n aprobada y con los datos de Calidad completos.
2. Crear ubicaciones sin clasificaciÃ³n y confirmar que la migraciÃ³n/configuraciÃ³n no las infiere por nombre. Asignar manualmente destinos diferenciados para refrigerador de materia prima, refrigerador de semielaborado, congelador de producto terminado, estantes de empaque y Ã¡rea de quÃ­micos.
3. Trasladar por actor administrador un lote refrigerado entre ubicaciones compatibles; rechazar traslado incompatible o sin permiso. Comprobar que una transferencia de lote retenido conserva `quarantine/hold` y no crea entrada ni libera stock.
4. En ciclo posterior, simular el cierre para discos, tequeÃ±os, empanadas y masas terminadas destinadas a congelaciÃ³n; verificar apartados, reservas/picking, estado fÃ­sico, resoluciÃ³n a congelado tras confirmaciÃ³n, merma, responsabilidad y reintentos sin duplicados.

### Primer ciclo de implementaciÃ³n: compatibilidad de queso rallado

- Se aÃ±adiÃ³ la migraciÃ³n `20261203000000_validate_prepared_storage_compatibility.sql`: clasifica ubicaciones mediante campos explÃ­citos de uso y condiciÃ³n, conserva sin clasificar las ubicaciones existentes y permite configurar condiciÃ³n, uso y destino habitual por materia prima. Queso rallado y jamÃ³n rallado quedan definidos como refrigerados; el destino requiere configuraciÃ³n administrativa explÃ­cita. Un trigger del servidor impide liberar un ingrediente preparado si su ubicaciÃ³n, uso o condiciÃ³n no coinciden con la polÃ­tica configurada y exige el destino habitual al liberarlo.
- La regresiÃ³n `cheese_preparation_cost_reconciliation.sql` ahora verifica rechazo atÃ³mico en almacÃ©n seco y en refrigeraciÃ³n de materias primas, aceptaciÃ³n en refrigeraciÃ³n de semielaborados despuÃ©s de inspecciÃ³n aprobada, y que una ubicaciÃ³n heredada siga sin clasificar. El fixture de jamÃ³n se ajustÃ³ a ubicaciones distintas de materia prima y semielaborado.
- Resultado automatizado: CI #4309 aprobÃ³ reconstrucciÃ³n limpia, db lint, regresiÃ³n SQL y tipos generados (`DATABASE_TYPES_CURRENT=OK`); build y Storybook tambiÃ©n pasaron. CI #4310 pasÃ³ para el Ãºltimo commit documental `c9258a6c`.
- Recorrido manual en desarrollo: se configurÃ³ explÃ­citamente `REF-SEMI-01` como ubicaciÃ³n refrigerada para semielaborados y se asignÃ³ como destino de `MP-QSO-RALLADO`. El simulacro listÃ³ solo `20261204000000_retain_and_correct_prepared_ingredient_storage.sql` para el proyecto `poglpqvmbrfcvtuspvtx`; esa migraciÃ³n se aplicÃ³. El lote `CHEESE-GRATED-afce1ac796234228bb205d9b731bee83` se retuvo y trasladÃ³ a RefrigeraciÃ³n de semielaborados, manteniendo 0.2370 kg apartados y fuera de disponibilidad. Una inspecciÃ³n nueva de 0.05 kg fue aprobada y Calidad lo liberÃ³ con caducidad temporal de prueba 2026-12-02; la vida Ãºtil operativa sigue pendiente de Calidad. Materias Primas mostrÃ³ 0.474 kg totales de queso rallado tras la liberaciÃ³n, el saldo esperado sin entrada duplicada.
- Pendiente en #8: traslados autorizados entre ubicaciones compatibles (ciclo actual) y cierre de jornada con apartado de producto terminado refrigerado destinado a congelaciÃ³n (ciclo posterior). La configuraciÃ³n explÃ­cita de ubicaciones/materiales y los destinos de solo lectura en PreparaciÃ³n ya estÃ¡n disponibles. El PR #137 sigue en borrador.

### CorrecciÃ³n trazable del lote de queso rallado liberado en seco

La revisiÃ³n del recorrido manual confirmÃ³ que `CHEESE-GRATED-afce1ac796234228bb205d9b731bee83` sigue disponible en almacÃ©n seco por una decisiÃ³n anterior de prueba. Esa decisiÃ³n histÃ³rica permanece intacta. Se aÃ±adiÃ³ `20261204000000_retain_and_correct_prepared_ingredient_storage.sql` para que Calidad/Admin retenga el lote, lo quite del saldo disponible, conserve cantidad y valor, y actualice su ubicaciÃ³n/condiciÃ³n al destino refrigerado configurado sin liberarlo. La salida de inventario registra el lote, inspecciÃ³n previa, estado y ubicaciÃ³n anterior, destino, cantidad, valor conservado, motivo, responsable y fecha. Un reintento devuelve el mismo movimiento.

La regresiÃ³n SQL modela el registro heredado con condiciÃ³n seca, verifica la retenciÃ³n y el movimiento Ãºnico, rechaza que la inspecciÃ³n anterior lo vuelva a liberar y requiere una inspecciÃ³n aprobada posterior y una decisiÃ³n de Calidad nueva para reingresarlo una sola vez. La pantalla de la inspecciÃ³n muestra la correcciÃ³n solo cuando detecta que un lote preparado disponible ya no coincide con su polÃ­tica; despuÃ©s ofrece iniciar una nueva inspecciÃ³n.

La regresiÃ³n tambiÃ©n comprueba que, mientras estÃ¡ retenido, el lote conserva sus 0.237 kg y el valor que ya tenÃ­a pero se excluye del saldo agregado y del consumo FEFO; la correcciÃ³n coloca el lote en una ubicaciÃ³n configurada como semielaborados refrigerados sin quitar el estado `hold`. Reintentar la operaciÃ³n atÃ³mica de retenciÃ³n/correcciÃ³n devuelve el movimiento original. Los destinos incompatibles y una llamada sin autorizaciÃ³n se rechazan sin cambiar lote, valor, saldo ni movimientos. La liberaciÃ³n posterior exige reinspecciÃ³n aprobada y decisiÃ³n autorizada de Calidad; un intento sin autorizaciÃ³n no escribe, y repetir la decisiÃ³n vÃ¡lida conserva un solo movimiento de entrada y el mismo saldo y valor.

**VerificaciÃ³n local de este cambio:** typecheck pasÃ³; 24 pruebas unitarias focalizadas pasaron; `git diff --check` pasÃ³. La regresiÃ³n SQL se validÃ³ en la base limpia de CI porque Docker no estÃ¡ instalado localmente. La migraciÃ³n se aplicÃ³ al proyecto Supabase de desarrollo despuÃ©s de revisar un simulacro que listÃ³ Ãºnicamente esa migraciÃ³n.

**CI #4309 pasÃ³ para `0f4622eb` en el PR #137:** `db:reset:test` reconstruyÃ³ la base desde cero y aplicÃ³ `20261204000000_retain_and_correct_prepared_ingredient_storage.sql`; `db lint`, `cheese_preparation_cost_reconciliation.sql` y `db:types:check` terminaron correctamente con `DATABASE_TYPES_CURRENT=OK`. La regresiÃ³n cubriÃ³ el saldo FEFO excluido durante retenciÃ³n con cantidad fÃ­sica y valor conservados; la ubicaciÃ³n semielaborado refrigerado y estado `hold`; el reintento sin movimientos/descuentos duplicados; rechazo atÃ³mico de destino incompatible y actor no autorizado; rechazo de la decisiÃ³n vieja, reinspecciÃ³n nueva aprobada, autorizaciÃ³n para liberar y reintento sin duplicar la entrada. Build (typecheck, lint, 1,291 pruebas y build) y Storybook pasaron. No hubo diferencia adicional de tipos en esta ejecuciÃ³n. CI #4310 tambiÃ©n pasÃ³ para el Ãºltimo commit `c9258a6c`.

**Recorrido manual en desarrollo:** se aplicÃ³ la migraciÃ³n tras confirmar el proyecto `poglpqvmbrfcvtuspvtx` y revisar el simulacro exacto. El lote `CHEESE-GRATED-afce1ac796234228bb205d9b731bee83` pasÃ³ de AlmacÃ©n de secos a RefrigeraciÃ³n de semielaborados en estado retenido, con 0.2370 kg apartados y fuera de inventario disponible. La inspecciÃ³n nueva aprobada fue de 0.05 kg; la liberaciÃ³n de Calidad conservÃ³ la ubicaciÃ³n refrigerada y registrÃ³ caducidad interna temporal 2026-12-02. Materias Primas mostrÃ³ 0.474 kg de queso rallado tras liberar, sin duplicar el saldo. El dato de 14 dÃ­as fue solo de prueba; la vida Ãºtil operativa sigue pendiente de Calidad. El PR #137 permanece en borrador; traslados generales y cierre de jornada siguen pendientes de ciclos posteriores.

### Segundo ciclo: traslado autorizado entre ubicaciones compatibles

- Se aÃ±adiÃ³ una regresiÃ³n SQL al flujo existente de preparaciÃ³n de queso. Cubre el traslado de un lote `hold` y de un lote `available`, la conservaciÃ³n de condiciÃ³n/cantidad/valor/estado, stock agregado inalterado, reintentos con una sola fila de auditorÃ­a, rechazo de destino incompatible, actor no administrador y reutilizaciÃ³n de clave con otro destino.
- La migraciÃ³n `20261205000000_transfer_raw_material_lots_between_compatible_locations.sql` agrega la RPC administrativa `transfer_raw_material_lot_location`. La RPC bloquea el lote durante el cambio, valida en servidor el uso y condiciÃ³n explÃ­citos de origen y destino, mantiene el estado actual y registra el movimiento de traslado sin entrada/salida de stock. Una clave idempotente serializa reintentos y no permite cambiar lote o destino.
- Se agregÃ³ `/inventory/lot-transfers`, enlazada desde Inventario. El operador autorizado ve condiciÃ³n, uso y estado de cada lote; elige solo destinos activos compatibles y proporciona motivo. La acciÃ³n vuelve a autorizar y llama la RPC. Si el origen no estÃ¡ clasificado o no hay destino compatible, la pantalla indica la configuraciÃ³n administrativa pendiente. El kardex distingue el movimiento como traslado y el historial de movimientos de producto no mezcla filas de materias primas.
- VerificaciÃ³n local: `tsc --noEmit` pasÃ³; 3 pruebas unitarias de Server Action pasaron. No se ejecutÃ³ la regresiÃ³n SQL en local porque este equipo no tiene Docker. CI #4312 fallÃ³ inicialmente por una expectativa de prueba que invertÃ­a el orden `destino/origen` de la nota de auditorÃ­a; la migraciÃ³n ya emitÃ­a esos campos en el orden correcto. Se corrigiÃ³ la aserciÃ³n y CI #4314 pasÃ³ sobre la base limpia para `f2ef071122aa6d4f168dbec36527a881c61b3696`: la migraciÃ³n, lint/seguridad/tipos de base, regresiÃ³n SQL, typecheck, lint, pruebas, build y Storybook terminaron correctamente. El archivo exacto `database.generated.ts` descargado del artefacto de CI #4312 se incorporÃ³ en un commit separado; el chequeo de tipos generados pasÃ³ en CI #4314 sin producir otro artefacto. CI #4315 pasÃ³ en el Ãºltimo commit `75ec5f54` con database, build y Storybook verdes. Para el recorrido manual se confirmÃ³ el proyecto `poglpqvmbrfcvtuspvtx`; el simulacro listÃ³ Ãºnicamente `20261205000000_transfer_raw_material_lots_between_compatible_locations.sql` y esa migraciÃ³n se aplicÃ³. En `/inventory/lot-transfers`, `CHEESE-GRATED-ae971126b37741359d1535287a30a0c5` se trasladÃ³ de `REF-SEMI-01` a `REF-SEMI-02`: quedÃ³ disponible con 0.237 kg y valor $30.5802. Materias Primas conservÃ³ el saldo agregado de queso rallado en 0.474 kg. Las ubicaciones originales permanecieron sin clasificaciÃ³n inferida. El PR #137 sigue en borrador; las incidencias de espera y proceso ya se muestran al cierre; su recorrido manual sigue pendiente.

### Tercer ciclo: rutas a congelaciÃ³n e incidencia de cierre

- La migraciÃ³n `20261206000000_route_finished_product_freezing_by_location.sql` registra la ubicaciÃ³n `REF-PT-ESPERA-CONG` como producto terminado refrigerado en la zona fÃ­sica `REFRIGERADOR`, diferenciada de semielaborados y sin inventar pasillo o posiciÃ³n. Calidad puede liberar el lote a esa espera refrigerada o directamente a congelaciÃ³n en proceso. Ambos saldos quedan fuera de reservas y picking y conservan el lote de origen.
- Desde espera refrigerada, iniciar congelaciÃ³n transfiere la cantidad elegida a proceso y la descuenta de la ubicaciÃ³n de espera. Confirmar la finalizaciÃ³n hace disponible Ãºnicamente el excedente tras apartar las 2 piezas de inspecciÃ³n y 3 de retenciÃ³n por lote. Las cantidades que permanezcan esperando o en proceso aparecen en `/lots/storage-conditions` bajo **Incidencias al cierre y congelaciones pendientes**. El administrador puede decidir continuar la congelaciÃ³n o registrar merma autorizada con motivo y trazabilidad.
- La regresiÃ³n `finished_product_quality_release.sql` cubre liberaciÃ³n en espera de 9 piezas, transferencia de 7 al proceso y conservaciÃ³n de 2 en espera; merma autorizada de esas 2; liberaciÃ³n directa de 6 al proceso; finalizaciÃ³n, muestreo, saldos por ubicaciÃ³n, trazabilidad, exclusiÃ³n de ATP/picking, incompatibilidades e idempotencia de reintentos.
- **CI #4323 pasÃ³ para `8be1046e68674a5f2e2f490d958a42c862192f7a` en PR #137:** base limpia, migraciones, db lint, regresiones SQL, tipos generados, typecheck, lint, pruebas, build y Storybook. Las regresiones confirmaron los movimientos de inicio ligados a la operaciÃ³n y el rechazo de nuevas decisiones cuando el proceso ya estÃ¡ resuelto. CI #4321 y #4322 detectaron aserciones SQL obsoletas; quedaron corregidas antes de la ejecuciÃ³n aprobada.
- **Recorrido manual en desarrollo:** se confirmÃ³ el proyecto `poglpqvmbrfcvtuspvtx`, se revisÃ³ el simulacro de `20261206000000_route_finished_product_freezing_by_location.sql` y el usuario aplicÃ³ la migraciÃ³n. Para `OP-48C354AB909042E699FEFBCDEA264188`, se liberaron 6 TequeÃ±os Party por congelaciÃ³n directa en `CONG-PT-01`; al finalizar, 5 quedaron apartados como muestras (2 de inspecciÃ³n inmediata y 3 de retenciÃ³n) y 1 crudo congelado disponible. Trazabilidad confirmÃ³ el lote `MP08-TEQ-PARTY-DIRECTA-6-20261124`, el consumo de 6 palitos Party del lote `CHEESE-CUT-73d64f595fbe42c8ba1e8dd89882b87c` y costo de $7.80.
- **Ruta desde espera refrigerada:** para `OP-EAE2307F9AC0469486414A4B712C95B2`, 6 piezas se liberaron en `REF-PT-ESPERA-CONG`, permanecieron fuera de disponibilidad, y al iniciar congelaciÃ³n pasaron a proceso en `CONG-PT-01`. Tras confirmar finalizaciÃ³n, 5 quedaron apartadas para Calidad y 1 congelada disponible. Trazabilidad confirmÃ³ el lote `MP08-TEQ-PARTY-ESPERA-6-20261124`, los mismos 6 palitos Party del lote de origen y costo de $7.80. En ambos recorridos se conservaron 6 piezas de producciÃ³n bruta.
- **CorrecciÃ³n operativa durante la prueba:** se iniciÃ³ por error una congelaciÃ³n de 6 piezas en `MP05-TEQ-PARTY-48-20261117`. Calidad confirmÃ³ que seguÃ­an sin congelarse y bajo condiciones aprobadas, y autorizÃ³ su retorno trazable a fresco. El saldo del lote regresÃ³ a 27 frescas, 7 crudas congeladas y 6 en proceso; no se borrÃ³ el movimiento ni se cambiÃ³ el estado de piezas ya congeladas.
- **Correcciones de los hallazgos de interfaz:** las tarjetas de congelaciÃ³n se identifican por `operation_id`; cantidad, destino, verificaciÃ³n y motivo usan nombres de campo especÃ­ficos de esa operaciÃ³n, y el servidor lee Ãºnicamente los campos asociados al ID enviado. Se desactiva el autocompletado en el formulario, evitando que entradas con nombres genÃ©ricos de incidencias hermanas se reutilicen. Para disponibilidad, el cÃ¡lculo ahora usa `max(requerido âˆ’ consumido, 0)` y compara el saldo disponible con ese pendiente; el faltante visible es Ãºnicamente `max(pendiente âˆ’ disponible, 0)`.
- **Regresiones automatizadas:** `storage-conditions-client.test.tsx` renderiza dos incidencias del mismo lote (1 y 6 pendientes, con motivos distintos), verifica la asociaciÃ³n de cada tarjeta y formulario, y confirma que editar una no modifica la otra. `storage-actions.test.ts` envÃ­a ambos grupos de campos y confirma que la acciÃ³n manda a la RPC solo cantidad, destino y motivo de la operaciÃ³n seleccionada. `production-order-contract.test.ts` confirma que una orden de 6/6 consumidos no tiene faltante aunque queden 3 piezas en stock y que una orden con 50 requeridas, 30 consumidas y 5 disponibles informa pendiente 20 y faltante 15. Resultado local: Vitest, 3 archivos y 18 pruebas aprobadas; ESLint focalizado, `tsc --noEmit` y `git diff --check` aprobados. **CI #4325 aprobÃ³ para el commit `d46a0cc374d0befe5342b09500cbc61962d0929a`** los jobs `build`, `database` (base limpia, regresiones y tipos) y `storybook`.
- **VerificaciÃ³n manual en navegador pendiente:** intentÃ© abrir el navegador de desarrollo con la herramienta de uso de computadora, pero el entorno devuelve `browsers: []` y `Computer Use native pipe is unavailable`. Por eso los dos recorridos se cubrieron con regresiones de componente/acciÃ³n y contrato, pero todavÃ­a no se afirma que se hayan repetido manualmente en navegador. PR #137 permanece en borrador hasta completar ese recorrido y confirmar CI para el Ãºltimo commit.

### Ciclo: destino automatico de recepcion

- Procurement conserva el flujo de recepcion y su clave idempotente; Inventory es propietario de la politica de conservacion y destino. El operador ya no elige una ubicacion arbitraria: la pantalla movil consulta la condicion, el uso y el destino configurados, muestra el codigo de ubicacion en solo lectura y bloquea la recepcion con una indicacion administrativa si falta configuracion o dejo de ser compatible.
- La accion vuelve a resolver la politica antes de llamar la RPC. La migracion `20261207000000_assign_receipts_to_configured_storage.sql` valida dentro de la transaccion de recepcion que material activo, uso, condicion, ubicacion habitual y lote en cuarentena coincidan; fija en el lote la condicion configurada. La recepcion no incrementa saldo disponible ni crea una entrada de inventario; Calidad conserva la ubicacion y contabiliza el lote una sola vez al liberarlo. Lotes existentes sin clasificacion no se modifican.
- Regresiones SQL agregadas/ajustadas en `purchase_receiving_quarantine.sql`, `purchase_order_presentations.sql`, `raw_material_quality_release.sql` y `rls_behavior.sql`: compatibilidad y destino persistido, cuarentena, destino incompatible, material sin politica y ausencia de registros/saldos parciales, recepcion idempotente y fixtures con configuracion explicita. Los lotes heredados no se clasifican automaticamente.
- Pruebas locales: 11 pruebas unitarias focalizadas pasaron; `pnpm.cmd run typecheck`, ESLint focalizado y `git diff --check` pasaron. **CI #4330 pasÃ³ en base limpia para el commit `f12beb9e032a88ca433f258d1ccda31efde86862`**: migraciones, regresiones SQL (incluidas recepciÃ³n/quarantena y referencias histÃ³ricas), tipos generados, typecheck, lint, pruebas, build y Storybook. No hubo cambio en `database.generated.ts`.
- **Recorrido manual en desarrollo (2026-11-25):** el usuario aplicÃ³ `20261207000000_assign_receipts_to_configured_storage.sql` en `poglpqvmbrfcvtuspvtx`. CreÃ³ `REF-MP-01` como ubicaciÃ³n de materia prima refrigerada y configurÃ³ Queso cheddar fuerte con ese destino. La recepciÃ³n mÃ³vil de `PO-20261125-7BE968` mostrÃ³ `REF-MP-01` como destino automÃ¡tico; se recibieron 0.01 kg en `MP08-AUTO-UBICACION-20261125-A`. Materias Primas mostrÃ³ el saldo de 0.01 kg y las ubicaciones `A-01-01-03, REF-MP-01`, confirmando que el lote nuevo usa el destino configurado y los lotes anteriores conservan su ubicaciÃ³n sin clasificaciÃ³n inferida. El usuario confirmÃ³ que se corrigieron los textos con codificaciÃ³n daÃ±ada en la recepciÃ³n mÃ³vil. `git diff --check` pasÃ³ para ese ajuste de textos; falta CI para el commit actualizado. PR #137 permanece en borrador.

### Correcciones de revision PR #137: masa, destinos y recepcion congelada

- El trigger de almacenamiento omite los lotes de masa intermedia identificados por `production_outputs.mass_quantity_produced`; conserva la cantidad decimal en kg y su ubicacion de semielaborados, sin crear saldos de piezas ni convertir 2.15 kg a entero. La regresion libera 2.15 kg y los reserva/consume despues, dejando 1.15 kg.
- Para una salida de producto terminado liberada por Calidad, el servidor exige ubicacion activa y clasificada como producto terminado refrigerado o congelado. La regresion intenta liberar a ubicacion sin clasificar y verifica que no queden lote, decision, operacion ni movimientos parciales. Lotes antiguos que no provienen de la liberacion atomica conservan compatibilidad.
- Se permite configurar materia prima comprada como congelada y recibirla unicamente en una ubicacion clasificada como materia prima congelada. Las regresiones rechazan refrigeracion y almacen seco sin escrituras parciales, y confirman en destino valido cantidad, valor, condicion congelada y cuarentena. Ingredientes preparados siguen excluidos de congelacion.
- Verificacion local: pruebas focalizadas de contratos y formulario (54), typecheck, ESLint focalizado y `git diff --check` pasaron. Docker no esta disponible localmente; las regresiones SQL de base limpia quedan pendientes de CI en PR #137.
- CI #4333 para `f10158626703a29d4e07cd96c70585cf31ded331` paso en `build` y `storybook`; `database` detecto que el fixture de congelacion seguia descontando la salida de espera refrigerada tras reiniciar el lote como existencia fresca. La regresion ahora verifica primero esa salida y elimina solo el movimiento de espera al preparar el fixture fresco. Se requiere una nueva ejecucion SQL en base limpia.
- CI #4334 para `2f1b504928ad067471674a4107e2839eb971ff77` paso en `build` y `storybook`; `database` alcanzo la asercion RLS y confirmo que la lectura de saldos por un usuario no administrador debe seguir devolviendo cero filas. Se corrigio la expectativa que habia quedado en uno al anadir el saldo del lote final.
- CI #4335 para `f2207ce21b5fc79c28c52001ddac20dbfcc257bf` paso en `build` y `storybook`; la suite FEFO `production_lot_release.sql` usaba un destino historico sin clasificar para una liberacion nueva. El fixture ahora clasifica la ubicacion como producto terminado refrigerado y normaliza solo esos lotes de prueba a fresco antes de probar picking; el enrutamiento se verifica en la regresion dedicada. Se requiere otra ejecucion de base limpia.
- CI #4336 para `65b33a1265576f577537a138432f7b867881da1d` paso en `build` y `storybook` y supero las pruebas SQL nuevas de enrutamiento, masa y recepcion congelada. `production_lot_release.sql` detecto que el montaje de la prueba intentaba normalizar lotes con el rol `authenticated`; se devuelve al rol de prueba antes de las escrituras directas de fixture. Se requiere repetir CI en base limpia.
- CI #4337 para `b2c03da5898fb2674c431dae8a5fae36085c0dab` paso en `build` y `storybook`; la suite FEFO aun invocaba el wrapper legado sin condicion, mientras los lotes ya tenian saldos por condicion. La fixture ahora retira 3 piezas frescas del primer lote y 2 del segundo mediante la RPC explicita, preservando el escenario de FEFO dividido.
- CI #4338 para `c6c1c981263c192b0bef102143153c0340a15d8e` paso en base limpia: `database`, `build` y `storybook` aprobados; typecheck, lint, pruebas y build tambien pasaron. Se validaron las regresiones SQL de masa intermedia, rechazo de destino sin clasificar, recepciÃ³n de materia prima congelada, restricciones de ingredientes preparados y picking FEFO por condiciÃ³n. PR #137 sigue abierto y sin fusionar.

### Correcciones adicionales de revisiÃ³n PR #137: liberaciÃ³n de masa y ubicaciones ocupadas

- La pantalla de liberaciÃ³n consulta tanto ubicaciones para producto terminado como semielaborados refrigerados. Al elegir una salida de masa muestra la cantidad de `mass_quantity_produced` en kg, filtra el destino a semielaborados refrigerados y transmite la inspecciÃ³n y ubicaciÃ³n seleccionadas en el envÃ­o. Las salidas de producto terminado conservan sus destinos de espera refrigerada y congelaciÃ³n.
- Una regresiÃ³n del formulario cambia entre una salida terminada de 6 unidades y una masa de 2.15 kg, verifica unidades/destinos disponibles y envÃ­a los datos del lote a la ubicaciÃ³n refrigerada de semielaborados. El recorrido SQL existente libera 2.15 kg, conserva ese saldo decimal y permite reservar/consumirlo despuÃ©s.
- La migraciÃ³n `20261209000000_protect_occupied_finished_storage_locations.sql` protege las ubicaciones de producto terminado al cambiar uso, condiciÃ³n, activaciÃ³n o eliminaciÃ³n lÃ³gica. Comprueba saldo disponible, espera refrigerada, congelaciÃ³n, producto congelado, operaciones activas y custodia de muestras de Calidad. Mientras existan cantidades en esa ubicaciÃ³n, rechaza reclasificaciÃ³n o desactivaciÃ³n sin alterar ubicaciÃ³n, lotes, saldos ni muestras.
- La regresiÃ³n SQL intenta reclasificar ubicaciones con saldo disponible y en congelador, desactivar ubicaciones de espera y congelador ocupados, y desactivar la ubicaciÃ³n de una muestra bajo custodia. Cada intento se rechaza y conserva sus cantidades y estado.
- VerificaciÃ³n local en `b44fbca2551c00fe58d291effc4b99bce1c27fad`: prueba del formulario aprobada (envÃ­o simulado incluido), `pnpm.cmd run typecheck`, ESLint focalizado y `git diff --check` aprobados. Docker no estÃ¡ instalado localmente; la regresiÃ³n de base limpia se ejecutÃ³ en CI.
- **CI #4340 aprobÃ³ los tres jobs sobre `b44fbca2551c00fe58d291effc4b99bce1c27fad`:** `database` reconstruyÃ³ Supabase desde cero, aplicÃ³ la migraciÃ³n nueva, aprobÃ³ `supabase db lint`, la regresiÃ³n `finished_product_quality_release.sql` (23 casos) y los tipos generados (`DATABASE_TYPES_CURRENT=OK`); `build` aprobÃ³ typecheck, lint, pruebas y build; `storybook` aprobÃ³ sus pruebas, construcciÃ³n y comparaciÃ³n visual. El PR #137 permanece abierto, listo para revisiÃ³n y sin fusionar.

### Carrera entre liberaciÃ³n y reclasificaciÃ³n de ubicaciÃ³n

- La migraciÃ³n `20261210000000_serialize_storage_policy_changes_with_quality_release.sql` toma `FOR SHARE` sobre la ubicaciÃ³n mientras valida la salida de masa o enruta la liberaciÃ³n de producto terminado. Ese bloqueo entra en conflicto con la actualizaciÃ³n que reclasifica o desactiva la ubicaciÃ³n; el guard de ediciÃ³n vuelve a evaluar los lotes y saldos despuÃ©s de esperar.
- `db:test:location-release-concurrency` corre dos sesiones PostgreSQL sincronizadas en ambos Ã³rdenes. Si la reclasificaciÃ³n toma primero el bloqueo, la liberaciÃ³n de 2.15 kg espera y rechaza la clasificaciÃ³n incompatible, sin crear lote, decisiÃ³n, operaciÃ³n ni movimientos. Si la liberaciÃ³n de producto terminado entra primero, la reclasificaciÃ³n espera y luego rechaza el cambio al detectar el saldo reciÃ©n creado; ubicaciÃ³n, lote y saldo siguen compatibles. El runner comprueba que cada sesiÃ³n realmente esperÃ³ por un lock y valida los estados finales.
- El runner se aÃ±adiÃ³ a `db:test:security`, que ejecuta el job de base desde una reconstrucciÃ³n limpia. La sintaxis Bash, JSON de `package.json` y `git diff --check` pasaron localmente. Docker Desktop no estÃ¡ disponible en este entorno, asÃ­ que no se ejecutÃ³ PostgreSQL localmente.
- **CI #4342 aprobÃ³ los tres jobs sobre `06066980260ca2e070676f801812bc4c292e3ebd`:** `database` pasÃ³ la reconstrucciÃ³n limpia, migraciones, regresiones, incluida la carrera de dos sesiones, y verificaciÃ³n de tipos; `build` aprobÃ³ typecheck, lint, pruebas y build; `storybook` aprobÃ³ pruebas, construcciÃ³n y comparaciÃ³n visual. El PR #137 permanece abierto y listo para revisiÃ³n, sin fusionar.

### AplicaciÃ³n en desarrollo y verificaciÃ³n manual #8 (2026-11-26)

- Proyecto confirmado: `poglpqvmbrfcvtuspvtx`. `supabase migration list` mostrÃ³ pendientes solamente las tres migraciones autorizadas; `supabase db push` las aplicÃ³ en orden y una consulta posterior confirmÃ³ las tres versiones registradas: `20261208000000`, `20261209000000` y `20261210000000`.
- En navegador se completÃ³ una orden de masa con cinco ingredientes consumidos. Calidad aprobÃ³ la salida de `2.1500 kg`; se liberÃ³ como `MP08-MASA-SEMI-215-20261126-A` con caducidad `2026-12-03` a `REF-SEMI-01` (RefrigeraciÃ³n de semielaborados). La consulta de `product_lots` confirmÃ³ cantidad inicial y saldo `2.1500`, estado `available` y esa misma ubicaciÃ³n.
- El primer render del listado de lotes mostraba errÃ³neamente â€œunidadesâ€ para la masa. `src/app/(admin)/lots/page.tsx` ahora consulta la salida vinculada y muestra `kg` cuando `mass_quantity_produced` existe; los lotes de producto terminado conservan â€œunidadesâ€. La regresiÃ³n `src/app/(admin)/lots/page.test.tsx` verifica ambas presentaciones. Prueba focalizada, typecheck y ESLint pasaron; el navegador confirmÃ³ `2.15 de 2.15 kg` para el lote de prueba.
- En `CONG-PT-01`, con lotes de producto terminado ocupando la ubicaciÃ³n, el intento de cambiar el uso de `Producto terminado` a `Materia prima` y el intento separado de desactivarla fueron rechazados por el servidor: â€œResolve available, waiting, freezing, frozen, or quality-custody product quantities before changing this location.â€ La fila y una consulta posterior conservaron `finished_product`, `frozen`, activa; la ubicaciÃ³n mantenÃ­a dos lotes con cantidad positiva. No hubo cambios parciales.
- **CI #4344 aprobÃ³ los tres jobs para `3318a5bce1abd1206f0f35c7fa8289398c18ebfb`**: `database`, `build` (incluidos typecheck, lint, pruebas y build) y `storybook`. [EjecuciÃ³n CI #4344](https://github.com/crumafood-create/CRUMA-Platform/actions/runs/45891839876).
- `next-env.d.ts` conserva su cambio local previo y no se incluyÃ³ en este trabajo.

### Brechas adicionales de preparaciÃ³n y traslado #8 (2026-11-26)

- La nueva migraciÃ³n `20261211000000_close_preparation_and_raw_storage_races.sql` aÃ±ade una protecciÃ³n Ãºnica en la inserciÃ³n de cada operaciÃ³n de preparaciÃ³n. Rechaza el lote fuente `frozen` antes de registrar corte, rallado de recorte o rallado de jamÃ³n; permite seguir con lotes refrigerados y conserva atomicidad, porque la RPC mantiene bloqueado el lote fuente mientras crea la operaciÃ³n.
- `transfer_raw_material_lot_location` ahora toma `FOR SHARE` en origen y destino antes de validar clasificaciÃ³n y trasladar. El lock serializa la operaciÃ³n con los cambios de uso, condiciÃ³n o activaciÃ³n; la RPC vuelve a validar la clasificaciÃ³n confirmada al soltar el lock.
- El guard de ubicaciÃ³n comprueba todos los lotes fÃ­sicos con cantidad positiva del material, sin limitarse a lotes preparados o a estado disponible. Esto incluye material comprado, cuarentena y retenciÃ³n, y bloquea reclasificaciÃ³n o desactivaciÃ³n si la nueva polÃ­tica queda incompatible.
- Las regresiones `cheese_preparation_cost_reconciliation.sql` y `ham_grating_cost_reconciliation.sql` prueban rechazo de origen congelado sin cambios de cantidad, valor, operaciones, lotes de salida o movimientos. La regresiÃ³n de queso incluye tanto corte como rallado de recorte.
- `db:test:location-transfer-concurrency` sincroniza dos sesiones en ambos Ã³rdenes: reclasificaciÃ³n primero obliga a esperar y hace que el traslado rechace la nueva polÃ­tica; traslado primero obliga a esperar y hace que la reclasificaciÃ³n rechace el lote reciÃ©n ubicado. La prueba de queso tambiÃ©n traslada lotes comprados disponibles y en cuarentena, y confirma que la ubicaciÃ³n no puede reclasificarse ni desactivarse.
- VerificaciÃ³n local: `bash -n` con Git Bash, parseo de `package.json` y `git diff --check` pasaron. No hay daemon Docker disponible en este equipo, por lo que las regresiones PostgreSQL quedan pendientes de CI en base limpia. Esta migraciÃ³n no se ha aplicado a desarrollo.
- CI #4346 y #4347 expusieron que la primera secuencia se verificaba despuÃ©s de ejecutar la segunda, que mueve el mismo lote. La regresiÃ³n comprueba ahora la clasificaciÃ³n incompatible confirmada, la conservaciÃ³n del lote en origen y la ausencia de movimiento inmediatamente despuÃ©s del primer rechazo; el assert final cubre el segundo orden. **CI #4348 aprobÃ³ los tres jobs sobre `de9d9b67c82bd5797a17cc78c6930632303f3957`**: base limpia ejecutÃ³ migraciones y regresiones de base de datos, y tambiÃ©n aprobaron build y Storybook. [EjecuciÃ³n CI #4348](https://github.com/crumafood-create/CRUMA-Platform/actions/runs/45897890165).

### Carreras restantes de ubicaciÃ³n #8 (2026-11-26)

- `20261212000000_serialize_freezing_and_storage_assignment.sql` sustituye `FOR KEY SHARE` por `FOR SHARE` al validar destinos en `start_product_lot_freezing`, `decide_product_lot_refrigerated_wait` y el trigger de asignaciÃ³n del destino habitual de materias primas. La fila de clasificaciÃ³n se protege durante cada validaciÃ³n/escritura; el rechazo de preparaciÃ³n desde lotes congelados de la migraciÃ³n anterior se conserva porque no existe un procedimiento aprobado de descongelaciÃ³n.
- `db:test:storage-writer-concurrency` usa dos sesiones solapadas para cada ruta en ambos Ã³rdenes: reclasificaciÃ³n antes y durante el inicio de congelaciÃ³n; reclasificaciÃ³n antes y durante la salida de espera refrigerada; reclasificaciÃ³n antes y durante la asignaciÃ³n del destino habitual. Cada rechazo comprueba su error de polÃ­tica y que no haya cambios parciales en operaciones, saldos, movimientos ni configuraciÃ³n. Los Ã³rdenes que permiten la escritura comprueban el estado compatible resultante.
- El fixture crea una entrada inicial en `inventory_movements` para que la disponibilidad FEFO sea real; la limpieza elimina esa entrada y deja separados los cuatro lotes y salidas de producciÃ³n. La prueba RLS actualiza su conteo de guards por las dos validaciones agregadas.
- VerificaciÃ³n local: prueba focalizada del inventario RLS (7 casos), `bash -n` mediante Git Bash y `git diff --check` aprobados. Docker Desktop no estÃ¡ disponible en este equipo, por lo que PostgreSQL se valida en CI en base limpia. La migraciÃ³n nueva no se aplica a desarrollo.
- **CI #4358 aprobÃ³ database, build y Storybook sobre `ec3e5f38ea9be4c2ed18dbb73ca9514113318081`**. El job `database` reconstruyÃ³ Supabase desde cero, aplicÃ³ las migraciones, aprobÃ³ el inventario RLS, la regresiÃ³n de concurrencia de seis secuencias, los rechazos sin cambios parciales y la verificaciÃ³n de tipos generados; `build` aprobÃ³ typecheck, lint, pruebas y compilaciÃ³n, y `storybook` aprobÃ³ sus pruebas y construcciÃ³n. [EjecuciÃ³n CI #4358](https://github.com/crumafood-create/CRUMA-Platform/actions/runs/45907279552).
- El PR #137 permanece abierto y listo para revisiÃ³n, sin fusionar. `next-env.d.ts` conserva su cambio local previo y no se incluye en este trabajo.

- Refuerzo de evidencia del runner (2026-11-26): antes de aceptar cada intercalacion, wait_for_blocking consulta pg_stat_activity y pg_blocking_pids hasta confirmar que el backend contendiente esta bloqueado por el backend esperado mientras este mantiene abierta la transaccion. Si no observa ese bloqueo, el caso falla e imprime ambas sesiones. Se mantienen el rechazo por el mensaje de politica esperado y los asserts posteriores de atomicidad, movimientos, saldos y configuracion. `bash -n` y git diff --check pasaron localmente; CI #4360 aprobo los tres jobs sobre 74c43ae24b42aaf3cfcf5e8ea2319a95f5dd1d6d, incluida la suite de base limpia. Docker no esta disponible localmente. El PR #137 sigue abierto y sin fusionar.

### Estado de migraciones en desarrollo #8 (2026-11-26)

- Proyecto enlazado confirmado: `poglpqvmbrfcvtuspvtx`. `supabase migration list` y `supabase db push --dry-run` coinciden: `20261208000000`, `20261209000000` y `20261210000000` estan registradas en desarrollo; siguen pendientes para el despliegue en desarrollo `20261211000000_close_preparation_and_raw_storage_races.sql` y `20261212000000_serialize_freezing_and_storage_assignment.sql`.
- CI #4361 reconstruyo una base limpia, aplico ambas migraciones y aprobo las regresiones, incluidas las carreras de `20261212000000`. Por tanto, las dos pendientes estan validadas unicamente en CI; no se aplicaron a desarrollo. El simulacro fue de solo lectura.


### DisposiciÃ³n de Calidad de congelados bajo umbral (#10, 2026-11-27)

- **Controles concretos aprobados:** Calidad revisa visualmente cada pieza (armado cerrado, integridad y ausencia de roturas visibles) y verifica la trazabilidad, ubicaciÃ³n congelada y que no haya desviaciones registradas de conservaciÃ³n. Solo libera piezas aceptadas con ambos controles conformes. Los rechazos quedan en custodia fuera del saldo disponible; las piezas consumidas en pruebas destructivas se registran aparte como merma de Calidad.
- **ExcepciÃ³n de testigo:** requiere confirmaciÃ³n explÃ­cita de Calidad y motivo; el sistema registra la leyenda â€œsin muestra testigo por excepciÃ³n autorizadaâ€, la persona autorizadora y la fecha de la decisiÃ³n. La excepciÃ³n no crea una retenciÃ³n ficticia ni reduce el plan estÃ¡ndar 2+3.
- **Conteo posterior a una excepciÃ³n:** el historial de congelaciones conserva el acumulado del lote. Si Calidad libera excepcionalmente 2 y despuÃ©s se confirman 3 nuevas, esas 3 quedan apartadas; el lote muestra 5 congeladas acumuladas y que faltan 2 para completar el apartado estÃ¡ndar. Las 2 liberadas no se descuentan otra vez. Con 2 liberadas + 7 nuevas, cinco de las siete nuevas se reservan para el plan 2+3 y las otras dos se habilitan junto a las dos anteriores. Confirmaciones pequeÃ±as sucesivas se suman al apartado; al alcanzar cinco se crea el plan estÃ¡ndar solo para ese nuevo saldo. Una nueva excepciÃ³n exige una fila nueva en el historial.
- **DiseÃ±o tÃ©cnico mÃ­nimo:** tabla auditable por decisiÃ³n y RPC transaccional propiedad de Quality; una columna de saldo conserva rechazadas en custodia. La RPC verifica la decisiÃ³n de Calidad, que se inspeccione el saldo pendiente completo y la ubicaciÃ³n congelada activa; actualiza el saldo del lote, el disponible conforme y la merma sin modificar costo. Un UUID idempotente evita duplicar decisiÃ³n o entrada. Inventory sigue siendo fuente de verdad de cantidades y picking.
- **Regresiones agregadas:** base SQL de liberaciÃ³n: aceptaciÃ³n 2+3; aceptaciÃ³n 2+7; varias confirmaciones 1+1 para completar la muestra; reintento; rechazo cuando falta control de proceso; suma exacta de aceptadas/rechazadas/destructivas; custodia de rechazos; merma separada; etiqueta, actor, fecha e historial. Vitest cubre validaciÃ³n del contrato y visualizaciÃ³n del lote 2+3. Typecheck local ejecutado.
- **Resultado local:** Vitest focalizado pasÃ³ 15 pruebas y `tsc --noEmit` pasÃ³. `git diff --check` pasÃ³. Docker no estÃ¡ disponible en esta mÃ¡quina; la regresiÃ³n PostgreSQL, el lint/build de CI y la validaciÃ³n en navegador quedan pendientes. La migraciÃ³n `20261221000000_dispose_under_threshold_frozen_lot_quality.sql` no se ha aplicado a ningÃºn Supabase.
- **Refuerzo aprobado antes del PR:** aceptar piezas requiere evidencia estructurada de un registro positivo de conservaciÃ³n con `folio`, `fecha/hora`, `lectura` y `especificacion`; â€œNo hay registros disponiblesâ€ no satisface el formato aunque se marque la verificaciÃ³n. El formulario explica que sin lectura verificable no se acepta saldo. La regresiÃ³n de contrato y SQL cubre la ausencia de registros.
- **Carrera de decisiones:** el runner de base abre dos sesiones administrativas y confirma con `pg_stat_activity`/`pg_blocking_pids` que la segunda decisiÃ³n queda realmente bloqueada mientras la primera mantiene el lote. Tras confirmar la primera, la segunda debe fallar por saldo de Calidad ya resuelto. El assert comprueba una sola decisiÃ³n, una sola entrada de inventario y exactamente dos piezas disponibles, sin saldo pendiente, rechazo ni merma duplicados.
- **VerificaciÃ³n local actualizada:** Vitest focalizado (2 archivos, 15 pruebas), typecheck, ESLint focalizado y `git diff --check` pasaron. El daemon Docker no estÃ¡ disponible; el runner concurrente y la regresiÃ³n PostgreSQL quedan para CI en base limpia. No se aplicÃ³ la migraciÃ³n remota.
- **Evidencia CI #4365:** tres jobs aprobados sobre `472c1de911cfd236fd89b668534bf795cd25e847`: `build`, `storybook` y `database`. La base limpia aplicÃ³ la migraciÃ³n, pasÃ³ las regresiones SQL y el runner de concurrencia; la comparaciÃ³n del generador de tipos tambiÃ©n pasÃ³. La migraciÃ³n continÃºa sin aplicarse a Supabase remoto y el recorrido manual queda pendiente.
- Follow-up #10: el campo de evidencia acepta especificacion con o sin tilde y canoniza la etiqueta antes de la RPC; el placeholder ya no sugiere datos de temperatura de refrigeracion. Vitest focalizado (19 pruebas), ESLint dirigido, typecheck y diff check aprobados. No se requiere ni se aplica una migracion remota nueva.

### Estado de implementaciÃ³n y validaciÃ³n de disposiciÃ³n bajo umbral (#10, 2026-11-29)

- **Implementado:** Quality valida la inspecciÃ³n del total pendiente, la suma exacta de aceptadas/rechazadas/destructivas, controles de proceso y evidencia positiva de conservaciÃ³n antes de liberar aceptadas. La excepciÃ³n de muestra testigo registra motivo, responsable, fecha e historial. La lectura del lote expone acumulado, faltante y decisiones; la RPC transaccional mantiene aceptadas disponibles, rechazos en custodia y pruebas destructivas como merma, con clave idempotente.
- **Validado en automatizaciÃ³n:** CI #4365 cubriÃ³ la migraciÃ³n y los escenarios SQL de control faltante, conservaciÃ³n sin registro, excepciÃ³n, 2+3, 2+7, confirmaciones pequeÃ±as, rechazos, merma, reintento y carrera de dos sesiones. CI #4367 volviÃ³ a pasar `build`, `storybook` y `database` sobre el commit `2ba9b31d` que incluye el ajuste para tildes; no hay cambios de comportamiento pendientes de esas ejecuciones.
- **Validado en navegador segÃºn el recorrido compartido:** un lote de 2 piezas bloqueÃ³ la aceptaciÃ³n sin evidencia positiva y luego registrÃ³ la excepciÃ³n con 2 aceptadas; en otro lote de 5 piezas, las 2 de inspecciÃ³n volvieron al lote y las 3 de retenciÃ³n quedaron apartadas. Esto valida la excepciÃ³n y el 2+3 estÃ¡ndar en lotes distintos.
- **Recorrido manual en desarrollo (2026-11-30, lote MP05-TEQ-PARTY-05-20261129):** despuÃ©s de registrar una excepciÃ³n de Calidad para 2 piezas aceptadas (evidencia identificada como simulada), se congelaron 3 piezas posteriores. La pantalla mostrÃ³ 2 crudas congeladas disponibles sin cambio, 3 nuevas pendientes de Calidad, acumulado 5 y faltante 2 del plan 2+3. El resultado coincide con el criterio: no se volvieron a apartar las 2 anteriores. CI ya cubre 2+7, confirmaciones pequeÃ±as, merma, rechazos, idempotencia y concurrencia; no se repitieron.
- **Formulario de conservaciÃ³n:** aprobado para #10 el 2026-11-30. Folio, fecha local, hora local, lectura y especificaciÃ³n se capturan por separado; Quality arma la cadena auditable en el orden canÃ³nico existente y seÃ±ala el dato faltante. No se cambia el esquema ni la RPC. Vitest del contrato (15) y de UI (3), TypeScript, ESLint focalizado y `git diff --check` pasan. ValidaciÃ³n manual de extremo a extremo: el usuario confirmÃ³ los campos y registrÃ³ una segunda decisiÃ³n de prueba simulada; el historial mostrÃ³ la evidencia compuesta y 3 inspeccionadas, 1 aceptada, 2 rechazadas. El saldo mostrÃ³ 3 disponibles, 2 rechazadas en custodia, acumulado congelado 5 y plan testigo aÃºn sin completar; las excepciones simuladas no cuentan como muestra testigo.
- **LÃ­mites:** esta sincronizaciÃ³n no aplicÃ³ migraciones. PR #138 documenta que `20261221000000_dispose_under_threshold_frozen_lot_quality.sql` ya se aplicÃ³ al proyecto de desarrollo; no se volviÃ³ a consultar ese estado. #10 permanece abierta hasta que el usuario decida su cierre.
### Detalle por producto y lote en el cierre diario de Calidad (2026-11-29)

- `/qa/retention` presenta cada muestra del cierre diario con producto, lote y cantidad, ademÃ¡s de los totales. Reutiliza las lÃ­neas histÃ³ricas de `quality_retention_daily_close_items`; no agrega migraciones ni modifica el proceso de cierre.
- Evidencia manual en desarrollo: el cierre `2026-11-29` mostrÃ³ 4 lotes de TequeÃ±os Party Queso Crudos con 3 piezas cada uno (12 en total); `2026-11-18` conservÃ³ 1 lote con 3 piezas. El detalle permanece visible aunque el estado actual de la muestra haya cambiado.
- VerificaciÃ³n local: 2 pruebas focalizadas, `tsc --noEmit`, ESLint focalizado y `git diff --check` pasaron. CI #4369 aprobÃ³ build, Storybook y database para el head `10fa0818`; PR #139 se fusionÃ³ como `6bb63ebf`. La historia #10 conserva criterios pendientes. [CI #4369](https://github.com/crumafood-create/CRUMA-Platform/actions/runs/46301204817).

- Muestreo 2+3: la tarjeta ahora muestra cuantas piezas estan apartadas para muestreo (N de 5), en vez de presentar el saldo pendiente como piezas faltantes. Tras resolver decisiones excepcionales que no cuentan como muestra testigo, el lote muestra 0 de 5 piezas apartadas; el saldo disponible y el rechazo en custodia se consultan en renglones separados. Regresion UI cubre 3 de 5 durante el apartado y 0 de 5 despues de resolverlo.

### Ciclo: tanda compartida de relleno 50/50 con pesaje neto

- La captura se etiqueta **Cantidad neta retirada**: kg de relleno sin recipiente. Se conserva el lote y cantidad asignados por FEFO en cada reserva.
- La reserva reduce la cantidad y el valor disponibles, sin cambiar la cantidad fÃ­sica del lote. La pantalla muestra cada lote FEFO y la cantidad reservada; el operador confirma quÃ© lotes retirÃ³. La confirmaciÃ³n descuenta cada lote una sola vez. El cierre bloquea cualquier reserva cuyo retiro fÃ­sico no se haya confirmado; los reintentos son idempotentes.
- La tanda escala con la orden y mantiene 50 % jamÃ³n rallado y 50 % queso rallado por peso. Los componentes se consumen y valoran una vez en la preparaciÃ³n; las Ã³rdenes consumidoras registran Ãºnicamente el relleno.
- RegresiÃ³n central: una tanda costeada de 0.5500 kg abastece dos Ã³rdenes. La primera retira 0.5200 kg, incorpora 0.5000 kg y dispone explÃ­citamente 0.0200 kg medidos como merma; la segunda incorpora 0.0300 kg. Se concilian cantidades, $10.6000 asignados al producto incorporado, $0.4000 a merma y saldo final cero. La regresiÃ³n tambiÃ©n verifica que la reserva reduzca disponibilidad antes de modificar cantidad fÃ­sica, que se bloquee el cierre sin confirmar el retiro y que el reintento no duplique el descuento.
- La regresiÃ³n concurrente mantiene una sesiÃ³n con la reserva y el retiro confirmados mientras otra orden solicita mÃ¡s saldo del disponible; la segunda debe esperar y rechazarse sin cambios parciales.
- VerificaciÃ³n local actual: 143 pruebas unitarias focalizadas, `tsc --noEmit` y ESLint focalizado pasan. El runner y las regresiones SQL estÃ¡n preparados, pero no se ejecutaron localmente porque Docker no tiene daemon accesible. No se aplicÃ³ la migraciÃ³n remota. El recorrido de navegador del consumo compartido y CI quedan pendientes; la historia no se cierra hasta completar ambos.
- RevisiÃ³n final: la migraciÃ³n tambiÃ©n bloquea el antiguo RPC de inicio cuando intenta insertar una reserva de ingrediente preparado como si ya estuviera retirada. La regresiÃ³n comprueba rechazo y atomicidad; una prueba existente del relleno ahora usa reserva FEFO, confirmaciÃ³n fÃ­sica y cierre con la ruta vigente.
- CI #4374 fallÃ³ por dos desajustes del head: la migraciÃ³n de preparaciones exigÃ­a una REF-SEMI-01 preconfigurada que no existe en una base limpia, y el inventario estÃ¡tico RLS conservaba el conteo anterior. La migraciÃ³n ahora provisiona la ubicaciÃ³n lÃ³gica refrigerada de semielaborados si falta, preserva coordenadas fÃ­sicas existentes y rechaza clasificaciones incompatibles; el test refleja las 226 polÃ­ticas y 111 guardas vigentes. La regresiÃ³n RLS focalizada pasa (7 pruebas). Se requiere nueva ejecuciÃ³n CI; SQL y navegador siguen pendientes.
- CI #4375 confirmÃ³ que la base limpia tampoco contiene todavÃ­a registros de catÃ¡logo para recorte y queso rallado: las migraciones posteriores los configuran si existen. La migraciÃ³n de almacenamiento conserva esa configuraciÃ³n condicional (acepta ambos ausentes; si alguno existe exige el par completo y mapeado) y no inventa materiales ni productos. La base real configurada sigue recibiendo la polÃ­tica habitual para ambos materiales. Se requiere otra reconstrucciÃ³n limpia en CI.
- CI #4376 aplicÃ³ todas las migraciones y detectÃ³ errores de lint en los alias JSON y la variable local de la nueva RPC de cierre; tambiÃ©n encontrÃ³ cuatro expectativas obsoletas de `create_production_order_draft` en `function_security.sql` (la firma vigente es `uuid,numeric,text,uuid`). Se corrigen los nombres/alias y la prueba de seguridad; la migraciÃ³n y las regresiones de dominio quedan pendientes de repeticiÃ³n CI.
- CI #4377 confirmÃ³ que lint y `function_security.sql` pasan tras la correcciÃ³n, y encontrÃ³ la misma firma antigua en la prueba estÃ¡tica de integraciÃ³n (`production-order-lifecycle-integration.test.ts`). Se actualiza su expectativa a la firma numÃ©rica vigente; el job `database` sigue ejecutando la regresiÃ³n y concurrencia del lote compartido.
- CI #4377 tambiÃ©n detectÃ³ que el wrapper de rallado de jamÃ³n aÃ±adido con caducidad seguÃ­a ejecutable por `PUBLIC`; se aÃ±ade una migraciÃ³n sucesora de privilegios para mantenerlo solo para `authenticated` (la RPC interna conserva su validaciÃ³n admin). El artefacto del generador se recuperÃ³ completo para actualizar los tipos versionados, sin ediciÃ³n manual. Se requiere nueva CI para validar estos ajustes y ejecutar las regresiones SQL.
- CI #4378 aplicÃ³ todas las migraciones, pasÃ³ `db lint`, seguridad de funciones y generaciÃ³n de tipos; la prueba de privilegios fallÃ³ por 12 permisos heredados de `GRANT ALL` en las vistas MRP recreadas por la migraciÃ³n de costo. La regresiÃ³n conserva la aserciÃ³n y ahora identifica vista, privilegio y rol.
- CI #4379 confirmÃ³ que la base reconstruye y que build/Storybook pasan. El diagnÃ³stico identificÃ³ `TRUNCATE`, `REFERENCES` y `TRIGGER` para `anon` y `authenticated` en `mrp_requirements` y `mrp_purchase_requirements`. La migraciÃ³n sucesora `20261228000000_harden_mrp_view_privileges.sql` las deja de solo lectura para autenticados y revoca el acceso anÃ³nimo; la prueba ahora exige esos permisos exactos. Las regresiones de dominio y concurrencia todavÃ­a no corrieron porque la verificaciÃ³n de privilegios se detuvo primero.
- CI #4380 pasÃ³ migraciones, lint, privilegios, seguridad de funciones y build/Storybook; `production_order_lifecycle.sql` encontrÃ³ que el trigger de variedad de masa interceptaba un duplicado del mismo producto antes del Ã­ndice Ãºnico. La migraciÃ³n `20261229000000_fix_recipe_mass_duplicate_item_guard.sql` omite el mismo producto en esa comparaciÃ³n para que el Ã­ndice Ãºnico rechace duplicados, sin aceptar una segunda variedad distinta. El caso central de 550 g y la concurrencia aÃºn no se ejecutaron por la detenciÃ³n temprana de este test.
- CI #4381 pasÃ³ migraciones, permisos, seguridad, generaciÃ³n de tipos, build y Storybook; el ciclo SQL alcanzÃ³ el inicio de orden y encontrÃ³ que la RPC heredada descuenta cantidad antes de insertar la reserva, lo que hacÃ­a que el nuevo snapshot de valor intentara aplicar el descuento otra vez. La migraciÃ³n `20261230000000_support_legacy_withdrawal_value_snapshot.sql` calcula el costo sobre la cantidad previa al retiro para esa ruta, preservando la validaciÃ³n de saldo disponible en la ruta nueva de reserva fÃ­sica. Las pruebas de ciclo posteriores, caso de 550 g y concurrencia siguen pendientes de nueva CI.
- CI #4382 ya pasa el retiro y el snapshot de valor del flujo antiguo; corrigiÃ³ la incompatibilidad anterior y build/Storybook pasan. El siguiente fallo es una expectativa antigua de FEFO: el plan de orden suma 1.0000 kg, pero la fixture esperaba reservar 1.0500 kg; con empate de caducidad se toma primero el lote con menor saldo (0.5000 kg) y luego 0.5000 kg del otro. Se actualiza la regresiÃ³n y el sobrante por lote a 0.0500 kg cada uno; no cambia el comportamiento de producciÃ³n. El caso de 550 g y la concurrencia aÃºn no se alcanzan.
- CI #4378 aplicÃ³ todas las migraciones y pasÃ³ `db lint` y `function_security.sql`; `table_privileges.sql` detectÃ³ 12 permisos peligrosos para `anon`/`authenticated`. Se amplÃ­a el mensaje de la regresiÃ³n para identificar tabla, privilegio y rol exactos; se conserva la aserciÃ³n estricta mientras se corrige el origen.

