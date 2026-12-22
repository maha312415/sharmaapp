<?php
declare(strict_types=1);

namespace VS\Services;

use PDOException;
use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Http\Request;
use VS\Validation\Validator;

final class CatalogService
{
    public function __construct(private Connection $db, private ActivityLogger $logger)
    {
    }

    public function list(Request $request): array
    {
        // Staff see active items only; administrators may ask for all.
        $all = $request->user['role'] === 'admin' && $request->query('include_inactive') === '1';
        $where = $all ? ['1 = 1'] : ['is_active = 1'];
        $params = [];
        if (($s = $request->query('search')) !== null) {
            $where[] = 'name LIKE ?';
            $params[] = '%' . addcslashes($s, '\\%_') . '%';
        }
        $rows = $this->db->all(
            'SELECT id, name, default_unit, is_active FROM food_catalog WHERE ' . implode(' AND ', $where) . ' ORDER BY name LIMIT 2000',
            $params
        );
        return ['items' => array_map(self::present(...), $rows)];
    }

    /** $id null = create, otherwise edit. */
    public function save(Request $request, ?int $id): array
    {
        $in = $request->json();
        $v = new Validator();
        $name = $v->text($in['name'] ?? null, 'name', 150, true);
        $unit = $v->text($in['default_unit'] ?? null, 'default_unit', 30);
        $v->check();

        try {
            return $this->db->transaction(function () use ($request, $id, $in, $name, $unit): array {
                if ($id === null) {
                    $this->db->run(
                        'INSERT INTO food_catalog (name, default_unit, created_by) VALUES (?, ?, ?)',
                        [$name, $unit, $request->user['id']]
                    );
                    $newId = $this->db->lastId();
                } else {
                    $old = $this->find($id, true);
                    // Leaving default_unit out keeps the existing unit.
                    $this->db->run(
                        'UPDATE food_catalog SET name = ?, default_unit = ?, updated_by = ? WHERE id = ?',
                        [$name, array_key_exists('default_unit', $in) ? $unit : $old['default_unit'], $request->user['id'], $id]
                    );
                    $newId = $id;
                }
                $this->logger->log($request, $id === null ? 'catalog.create' : 'catalog.update', 'food', $newId, ['name' => $name]);
                return self::present($this->find($newId));
            });
        } catch (PDOException $e) {
            if (($e->errorInfo[1] ?? 0) === 1062) {
                throw new ApiException(409, 'DUPLICATE_NAME', 'This food item is already in the catalogue.');
            }
            throw $e;
        }
    }

    public function setStatus(Request $request, int $id): array
    {
        $v = new Validator();
        $active = $v->bool($request->json()['is_active'] ?? null, 'is_active');
        $v->check();
        return $this->db->transaction(function () use ($request, $id, $active): array {
            $this->find($id, true);
            $this->db->run('UPDATE food_catalog SET is_active = ?, updated_by = ? WHERE id = ?', [$active, $request->user['id'], $id]);
            $this->logger->log($request, $active ? 'catalog.activate' : 'catalog.deactivate', 'food', $id);
            return self::present($this->find($id));
        });
    }

    private function find(int $id, bool $lock = false): array
    {
        return $this->db->one('SELECT id, name, default_unit, is_active FROM food_catalog WHERE id = ?' . ($lock ? ' FOR UPDATE' : ''), [$id])
            ?? throw ApiException::notFound('Food item');
    }

    private static function present(array $r): array
    {
        return ['id' => (int) $r['id'], 'name' => $r['name'], 'default_unit' => $r['default_unit'], 'is_active' => (bool) $r['is_active']];
    }
}
