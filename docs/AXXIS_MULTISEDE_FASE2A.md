# Axxis — v2.0.0 en desarrollo / Fase 2A
**Base auditada:** v1.57.1, commit `9a1603547a681046aa9884ff949af3fc5425f65f`. No es una versión productiva.

## Alcance y decisiones confirmadas

- Solo Tu Huella Vet tendrá sedes. Conservar la empresa 1, el entorno 1 `TU_HUELLA_VET` como Matriz; no modificar los entornos 2 (Hacienda Agusbella) ni 3 (Académico).
- El inventario 1 `Inventario principal` es la bodega central de Tu Huella Vet (confirmado por Matías). Conserva su ID, nombre, entorno histórico, asociaciones, lotes y movimientos.
- En el snapshot original el inventario 7 es el principal de Matriz y sus áreas tienen IDs 9, 10, 11 y 12. En la copia del trabajo son 4, 6, 7, 8 y 9 respectivamente. La migración resuelve estas cinco áreas por nombre exacto, entorno y estado activo; conserva el ID 1 del central. **Todavía no se modifica el algoritmo de selección predeterminada de inventario**: la clasificación es preparatoria. Compras, ventas y consumo clínico deberán pasar por pruebas antes de cambiar este comportamiento.
- Alpallana queda reservada con un ID generado por MySQL, sin membresías, propietarios, pacientes, productos asociados, existencias, ventas, secuencias ni configuración fiscal. El contexto nace con `activo=0`, `es_productivo=0`, `permite_facturacion_real=0`.
- Cinco inventarios vacíos: Principal, Farmacia, Bodega, Veterinaria, Hospitalización. No copiar precios, productos, servicios, propietarios ni fichas clínicas.
- `sedes_veterinarias` registra la clasificación; `inventarios_veterinarios` clasifica el almacén central y las áreas de cada sede. El central queda con FK a su inventario histórico y sede nula. La tabla existente `inventarios.entorno_id` no cambia. Un almacén central y un inventario por tipo por sede están protegidos mediante claves únicas. La pertenencia se verifica en la migración; futuras operaciones requieren validación de servicio.
- El código reservado se excluye del selector y de la selección por ID incluso para administradores. El middleware de entorno vuelve a comprobar la vigencia del entorno, cuenta y membresía; la asignación de rol anterior no da acceso si la membresía fue desactivada. El código reservado tampoco se puede crear desde el formulario administrativo. El indicador de superadministrador se comprueba desde BD al seleccionar un entorno.
- El selector actual muestra Matriz como sede. Alpallana no aparece operativa. La agrupación final Tu Huella Vet → sede, los tokens ligados al contexto para pestañas abiertas, permisos y perfiles por sede quedan para fase 2B. Los accesos directos a servicios, trabajos de fondo y rutas auxiliares se revisarán antes de habilitar la sede.
- No se cambia todavía la lógica de transferencias. Habrá traspasos explícitos con origen y destino autorizados, despacho, tránsito, recepción, conservación de lotes y costos, reverso y auditoría. El inventario central no será stock disponible automático de una sede.
- No se activa iConta ni se define RUC/establecimiento/punto de emisión de Alpallana. Conservar los documentos históricos y los pendientes de Matriz.

## Instalación local

1. Usar una **copia aislada de desarrollo** con respaldo de datos completo y restauración verificada. El dump DDL auditado contiene DROP TABLE y no incluye registros: no importarlo sobre la BD con datos. La migración admite IDs distintos para las cinco áreas de Matriz, siempre que cada nombre funcional coincida de forma única y existan exactamente seis inventarios activos. El central debe conservar el ID 1.
2. En Git Bash, desde la raíz del proyecto local, verificar que no hay cambios sin guardar:
   ```bash
   cd /c/xampp/htdocs/tuhuellavet
   git status --short
   git fetch origin
   ```
   Si la salida del estado contiene cambios propios, guardarlos antes de cambiar de rama. No resetear ni sobrescribir trabajo local.
3. Descargar directamente de GitHub la rama de desarrollo (solo en la primera prueba):
   ```bash
   git switch --track origin/feature/thv-multisede
   git pull --ff-only
   git log -1 --oneline
   ```
   Si la rama ya existe localmente, usar `git switch feature/thv-multisede` y luego `git pull --ff-only origin feature/thv-multisede`. No fusionar con main ni ejecutar en el servidor de producción.
4. Antes de cargar la migración, verificar que la conexión de la aplicación y MySQL Workbench apunta a una BD local aislada, nunca al servidor real. Registrar los contadores exactos de la copia antes de migrar. Instalar primero el código con la reserva. Ejecutar `scripts/migrations/20261226_thv_multisede_fase2a.sql` con un cliente MySQL que admita DELIMITER y permisos CREATE ROUTINE, EXECUTE y DDL. Usar MySQL 8.0.46 (no asumir compatibilidad MariaDB sin pruebas). Seleccionar manualmente la base local correspondiente; el script no incluye USE.
5. El procedimiento valida el ID del central y resuelve las cinco áreas por nombres completos, con la colación de la BD, evita contextos previos no reconocidos y ejecuta las inserciones en una transacción. Las dos tablas nuevas son DDL y MySQL las confirma fuera de la transacción. Si ocurre un error, detenerse y compartir el mensaje: no forzar el script ni habilitar el entorno. Las tablas nuevas pueden quedar vacías. Repetir solo con la misma copia consistente. La segunda ejecución verifica la reserva y no duplica los registros.
6. Ejecutar `scripts/migrations/20261226_thv_multisede_fase2a_verificacion.sql` y compartir las tres salidas. En el snapshot original: ID 1 tiene 5 asociaciones y 8 movimientos; 7 tiene 244/505; 9 tiene 22/34; 10 tiene 0/0; 11 tiene 20/24; 12 tiene 1/1. Los 572 movimientos son históricos, no deben variar por la migración. El ID 8 de Hacienda en el snapshot original permanece intacto; en la copia del trabajo es 5. En esta última se observaron 160 asociaciones y 193 movimientos, que deben conservarse. Los cinco inventarios nuevos deben tener cero asociaciones/movimientos y Alpallana cero membresías, propietarios, pacientes, ventas, secuencias y configuraciones.
7. Validar sintaxis PHP modificada desde Git Bash (ajustar PHP a la instalación):
   ```bash
   for f in app/Models/Environment.php app/Middlewares/EnvironmentMiddleware.php app/Services/AuthService.php app/Services/AdminService.php app/Views/auth/select-environment.php tests/Security/VeterinarySiteReservationTest.php; do
       /c/xampp/php/php.exe -l "$f" || break
   done
   ```
   El bootstrap PHPUnit impone `APP_ENV=testing` y `DB_DATABASE=tuhuellavet_qa`. Preparar una copia **exclusivamente QA** del snapshot con esta migración aplicada. Revisar host, puerto y DB; no ejecutar contra la base productiva. Ejecutar:
   ```bash
   /c/xampp/php/php.exe vendor/bin/phpunit tests/Security/VeterinarySiteReservationTest.php
   /c/xampp/php/php.exe vendor/bin/phpunit --testsuite Security
   ```
   El test temporalmente intenta activar Alpallana y agregar una membresía dentro de una transacción, verifica el rechazo y hace rollback. La copia QA debe disponer de una cuenta activa.

## Pruebas manuales obligatorias

- Acceder a Matriz con perfil habitual, cambiar de rol y comprobar clientes, pacientes, inventarios, caja y consultas de solo lectura.
- Acceder a Hacienda y Académico con sus perfiles habituales; no deben pedir sede ni cambiar permisos.
- Como superadministrador verificar que Alpallana no está disponible. En QA enviar POST /seleccionar-entorno con token CSRF válido y el ID generado de Alpallana; debe rechazarlo sin cambiar el contexto activo.
- Desactivar una membresía de una cuenta QA normal mientras su sesión existe; el middleware debe denegar la próxima solicitud al entorno. Restaurar la membresía.
- Confirmar que no aparecieron ventas, movimientos, productos asociados ni facturas nuevas en la reserva. No provocar ventas o emisiones reales al ejecutar pruebas.
- Comparar los contadores del preflight original después de aplicar esta fase. El agregado de Matriz/Hacienda/Académico debe permanecer igual, salvo registros de auditoría legítimos de pruebas posteriores. No borrar auditoría global.

## Validación realizada en la preparación del parche

Se contrastaron tablas y columnas con Dump20261226.sql y el commit remoto main verificado. Una simulación SQLite con datos sintéticos extraídos de los contadores (no datos personales) ejecutó las inserciones aisladas y las consultas de comprobación: mantuvo los 572 movimientos, las asociaciones originales, los 7 inventarios preexistentes, clasificó 11 inventarios veterinarios y detectó movimientos/membresías indebidos en Alpallana. Se verificaron los predicados de exclusión aun con activo=1.

**Límite:** no se ejecutó el procedimiento completo en MySQL, PHP lint, PHPUnit ni pruebas web. El entorno de preparación no disponía de PHP/MySQL y no estaba conectado a la BD real. La simulación no sustituye esas pruebas. La fase 2A se considera preparada para QA, no aprobada para producción.

## Reversión

No hay un rollback destructivo automatizado. Para revertir en desarrollo, volver a la rama base con Git (guardando cambios propios) y restaurar el respaldo de la BD QA aislada. No eliminar manualmente contextos ni inventarios si se han generado nuevas relaciones. No ejecutar DROP sobre la base real.

## Próximo paso

Una vez aprobada esta fase en QA: selector agrupado, asignaciones de usuarios y control de contexto; posteriormente separación de fichas/operaciones, inventario, movimientos intersedes y fiscal. **No habilitar Alpallana modificando flags manualmente.** La habilitación deberá retirar de forma explícita la reserva de código únicamente tras la aprobación de las fases de aislamiento, conciliación y facturación.

## Revisión de portabilidad

La resolución dinámica sustituye los IDs fijos tanto en las inserciones como en la verificación de reejecución. Ejecutar en QA con ambos conjuntos de IDs, repetir la migración y comprobar que no duplica registros. Probar también nombres ausentes o ambiguos en copias desechables y verificar rollback. Esta revisión requiere validación real en MySQL 8.0.46; no se considera aprobada para producción.
