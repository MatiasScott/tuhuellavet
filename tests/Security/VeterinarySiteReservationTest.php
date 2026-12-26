<?php

declare(strict_types=1);

namespace Tests\Security;

use App\Core\Session;
use App\Models\Environment;
use App\Services\AuthService;
use Tests\TestCase;

/**
 * Ejecutar exclusivamente en una copia de desarrollo con la fase 2A migrada.
 * El cambio temporal de activo y la afiliación de prueba se revierten.
 */
class VeterinarySiteReservationTest extends TestCase
{
    private function reservationId(): int
    {
        if (!$this->tableExists('sedes_veterinarias') || !$this->tableExists('inventarios_veterinarios')) {
            $this->markTestSkipped('Aplicar la migración 20261226_thv_multisede_fase2a.sql en desarrollo.');
        }
        $stmt = $this->db()->prepare('SELECT id FROM entornos WHERE codigo=?');
        $stmt->execute([Environment::RESERVED_VETERINARY_CODE]);
        $id = (int)$stmt->fetchColumn();
        $this->assertGreaterThan(0, $id, 'La sede reservada no existe.');
        return $id;
    }

    public function testReservationAndWarehouseClassification(): void
    {
        $id = $this->reservationId();
        $stmt = $this->db()->prepare('SELECT activo,es_productivo,permite_facturacion_real FROM entornos WHERE id=?');
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        $this->assertSame([0,0,0], array_map('intval', array_values($row)));

        $this->assertSame('CENTRAL', $this->db()->query('SELECT tipo FROM inventarios_veterinarios WHERE inventario_id=1 AND sede_entorno_id IS NULL')->fetchColumn());
        $this->assertSame('PRINCIPAL', $this->db()->query('SELECT tipo FROM inventarios_veterinarios WHERE inventario_id=7 AND sede_entorno_id=1')->fetchColumn());

        $stmt = $this->db()->prepare('SELECT COUNT(*) FROM inventarios_veterinarios iv JOIN inventarios i ON i.id=iv.inventario_id WHERE iv.sede_entorno_id=? AND i.entorno_id=?');
        $stmt->execute([$id,$id]);
        $this->assertSame(5, (int)$stmt->fetchColumn());

        $stmt = $this->db()->prepare('SELECT COUNT(*) FROM movimientos_inventario mi JOIN inventarios i ON i.id=mi.inventario_id WHERE i.entorno_id=?');
        $stmt->execute([$id]);
        $this->assertSame(0, (int)$stmt->fetchColumn());

        $stmt = $this->db()->prepare('SELECT COUNT(*) FROM inventario_productos ip JOIN inventarios i ON i.id=ip.inventario_id WHERE i.entorno_id=?');
        $stmt->execute([$id]);
        $this->assertSame(0, (int)$stmt->fetchColumn());
    }

    public function testAlpallanaRemainsUnselectableEvenIfActivatedByMistake(): void
    {
        $id = $this->reservationId();
        $db = $this->db();
        $userId = (int)$db->query('SELECT id FROM usuarios WHERE activo=1 AND deleted_at IS NULL ORDER BY id LIMIT 1')->fetchColumn();
        $this->assertGreaterThan(0, $userId, 'Se requiere una cuenta activa en la copia de pruebas.');
        $previousSession = $_SESSION ?? [];
        $this->assertFalse($db->inTransaction(), 'La prueba debe disponer de su propia transacción.');
        $db->beginTransaction();

        try {
            $db->prepare('UPDATE entornos SET activo=1 WHERE id=?')->execute([$id]);
            $db->prepare('INSERT INTO usuarios_entornos(usuario_id,entorno_id,activo) VALUES (?,?,1)')->execute([$userId,$id]);

            $model = new Environment();
            $this->assertNull($model->activeForOperations($id));
            $this->assertNotContains($id, array_map('intval', array_column($model->allActive(), 'id')));
            $this->assertNull($model->findForUser($userId, $id));

            // Una sesión con el indicador de administrador no evita la reserva.
            Session::put('auth_user', ['id'=>$userId,'is_super_admin'=>true]);
            $this->assertFalse((new AuthService())->selectEnvironment($id));
            Session::put('active_environment_id', $id);
            $this->assertFalse((new AuthService())->selectRole('SUPER_ADMINISTRADOR'));
        } finally {
            $_SESSION = $previousSession;
            $db->rollBack();
        }
    }

    public function testOtherEnvironmentsRetainAccess(): void
    {
        $model = new Environment();
        foreach ([1=>'TU_HUELLA_VET',2=>'HACIENDA_AGUSBELLA',3=>'ACADEMICO'] as $id=>$code) {
            $this->assertSame($code, $model->activeForOperations($id)['codigo'] ?? null);
        }
    }
}
