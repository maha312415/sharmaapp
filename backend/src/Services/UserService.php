<?php
declare(strict_types=1);

namespace VS\Services;

use PDOException;
use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Http\Request;
use VS\Repositories\UserRepository;
use VS\Validation\Validator;

/** Administrator-only operations (enforced by the routes). */
final class UserService
{
    public function __construct(
        private Connection $db,
        private UserRepository $users,
        private ActivityLogger $logger
    ) {
    }

    public function list(): array
    {
        $rows = $this->db->all('SELECT * FROM users WHERE deleted_at IS NULL ORDER BY full_name, id');
        return ['users' => array_map(UserRepository::present(...), $rows)];
    }

    public function get(int $id): array
    {
        return UserRepository::present($this->users->find($id) ?? throw ApiException::notFound('User'));
    }

    public function create(Request $request): array
    {
        $in = $request->json();
        $v = new Validator();
        $username = $v->username($in['username'] ?? null);
        $name = $v->text($in['full_name'] ?? null, 'full_name', 120, true);
        $phone = $v->phone($in['phone'] ?? null, 'phone');
        $role = $this->role($v, $in['role'] ?? 'staff');
        $password = $v->password($in['password'] ?? null, 'password', $username ?? '');
        $v->check();

        try {
            return $this->db->transaction(function () use ($request, $username, $name, $phone, $role, $password): array {
                $this->db->run(
                    'INSERT INTO users (username, password_hash, full_name, phone, role, must_change_password, created_by)
                     VALUES (?, ?, ?, ?, ?, 1, ?)',
                    [$username, password_hash($password, PASSWORD_DEFAULT), $name, $phone, $role, $request->user['id']]
                );
                $id = $this->db->lastId();
                $this->logger->log($request, 'user.create', 'user', $id, ['username' => $username, 'role' => $role]);
                return $this->get($id);
            });
        } catch (PDOException $e) {
            if (($e->errorInfo[1] ?? 0) === 1062) {
                throw new ApiException(409, 'USERNAME_TAKEN', 'This username is already in use.');
            }
            throw $e;
        }
    }

    /** Updates name, phone, role and/or active flag; only the supplied keys change. */
    public function update(Request $request, int $id, ?array $only = null): array
    {
        $in = $request->json();
        if ($only !== null) {
            $in = array_intersect_key($in, array_flip($only));
            if (count($in) !== count($only)) {
                throw ApiException::invalid([$only[0] => 'This field is required.']);
            }
        }
        $v = new Validator();
        $changes = [];
        if (array_key_exists('full_name', $in)) {
            $changes['full_name'] = $v->text($in['full_name'], 'full_name', 120, true);
        }
        if (array_key_exists('phone', $in)) {
            $changes['phone'] = $v->phone($in['phone'], 'phone');
        }
        if (array_key_exists('role', $in)) {
            $changes['role'] = $this->role($v, $in['role']);
        }
        if (array_key_exists('is_active', $in)) {
            $changes['is_active'] = $v->bool($in['is_active'], 'is_active');
        }
        if ($changes === []) {
            $v->fail('body', 'Nothing to update.');
        }
        $v->check();

        return $this->db->transaction(function () use ($request, $id, $changes): array {
            // Lock all admin rows first so two admins cannot demote each other at once.
            $admins = $this->db->all("SELECT id FROM users WHERE role = 'admin' AND is_active = 1 AND deleted_at IS NULL ORDER BY id FOR UPDATE");
            if (!in_array((int) $request->user['id'], array_map('intval', array_column($admins, 'id')), true)) {
                throw ApiException::forbidden();
            }
            $user = $this->users->find($id, true) ?? throw ApiException::notFound('User');
            $losesAdmin = $user['role'] === 'admin' && $user['is_active']
                && (($changes['role'] ?? 'admin') !== 'admin' || ($changes['is_active'] ?? true) === false);
            if ($losesAdmin && $id === (int) $request->user['id']) {
                throw new ApiException(409, 'CANNOT_CHANGE_SELF', 'You cannot deactivate yourself or remove your own admin role.');
            }
            // Column names come from the fixed list above, never from the request.
            $set = implode(', ', array_map(static fn (string $c): string => "{$c} = ?", array_keys($changes)));
            $this->db->run("UPDATE users SET {$set} WHERE id = ?", [...array_values($changes), $id]);
            if (($changes['is_active'] ?? true) === false) {
                $this->users->revokeSessions($id);
            }
            $this->logger->log($request, 'user.update', 'user', $id, $changes);
            return $this->get($id);
        });
    }

    public function resetPassword(Request $request, int $id): array
    {
        return $this->db->transaction(function () use ($request, $id): array {
            $this->applyTemporaryPassword($request, $id);
            $this->db->run(
                "UPDATE password_reset_requests SET status = 'completed', handled_by = ?, handled_at = UTC_TIMESTAMP()
                  WHERE user_id = ? AND status = 'pending'",
                [$request->user['id'], $id]
            );
            return ['password_reset' => true];
        });
    }

    public function resetRequests(Request $request): array
    {
        $status = $request->query('status') ?? 'pending';
        if (!in_array($status, ['pending', 'completed', 'rejected'], true)) {
            throw ApiException::invalid(['status' => 'Use pending, completed or rejected.']);
        }
        $rows = $this->db->all(
            'SELECT r.id, r.user_id, u.username, u.full_name, r.status, r.requested_at, r.handled_at
               FROM password_reset_requests r JOIN users u ON u.id = r.user_id
              WHERE r.status = ? AND u.deleted_at IS NULL ORDER BY r.requested_at DESC, r.id DESC LIMIT 200',
            [$status]
        );
        foreach ($rows as &$r) {
            $r['requested_at'] = UserRepository::utc($r['requested_at']);
            $r['handled_at'] = UserRepository::utc($r['handled_at']);
        }
        return ['requests' => $rows];
    }

    public function handleResetRequest(Request $request, int $requestId, bool $complete): array
    {
        return $this->db->transaction(function () use ($request, $requestId, $complete): array {
            $row = $this->db->one('SELECT * FROM password_reset_requests WHERE id = ? FOR UPDATE', [$requestId])
                ?? throw ApiException::notFound('Reset request');
            if ($row['status'] !== 'pending') {
                throw new ApiException(409, 'ALREADY_HANDLED', 'This request has already been handled.');
            }
            if ($complete) {
                $this->applyTemporaryPassword($request, (int) $row['user_id']);
            }
            $status = $complete ? 'completed' : 'rejected';
            $this->db->run(
                'UPDATE password_reset_requests SET status = ?, handled_by = ?, handled_at = UTC_TIMESTAMP() WHERE id = ?',
                [$status, $request->user['id'], $requestId]
            );
            $this->logger->log($request, "user.reset_request_{$status}", 'user', (int) $row['user_id']);
            return ['id' => $requestId, 'status' => $status];
        });
    }

    private function applyTemporaryPassword(Request $request, int $userId): void
    {
        if ($userId === (int) $request->user['id']) {
            throw new ApiException(409, 'CANNOT_CHANGE_SELF', 'Use Change Password for your own account.');
        }
        $user = $this->users->find($userId, true) ?? throw ApiException::notFound('User');
        $v = new Validator();
        $password = $v->password($request->json()['temporary_password'] ?? null, 'temporary_password', $user['username']);
        $v->check();
        $this->users->setPassword($userId, $password, true);
        $this->users->revokeSessions($userId);
        $this->db->run('DELETE FROM login_attempts WHERE username = ?', [$user['username']]);
        $this->logger->log($request, 'user.password_reset', 'user', $userId);
    }

    private function role(Validator $v, mixed $role): ?string
    {
        if (!in_array($role, ['admin', 'staff'], true)) {
            $v->fail('role', 'Use admin or staff.');
            return null;
        }
        return $role;
    }

    public function activity(Request $request): array
    {
        $v = new Validator();
        $where = ['1 = 1'];
        $params = [];
        if (($a = $request->query('action')) !== null) {
            $where[] = 'action = ?';
            $params[] = $a;
        }
        if (($u = $request->query('user_id')) !== null) {
            $where[] = 'user_id = ?';
            $params[] = $v->int($u, 'user_id', 1, PHP_INT_MAX);
        }
        $page = $v->int($request->query('page') ?? '1', 'page', 1, 100000);
        $perPage = $v->int($request->query('per_page') ?? '50', 'per_page', 1, 100);
        $v->check();
        $sql = implode(' AND ', $where);
        $total = (int) $this->db->value("SELECT COUNT(*) FROM activity_logs WHERE {$sql}", $params);
        $offset = ($page - 1) * $perPage;
        $rows = $this->db->all(
            "SELECT id, user_id, username, action, entity_type, entity_id, details, ip_address, created_at
               FROM activity_logs WHERE {$sql} ORDER BY id DESC LIMIT {$perPage} OFFSET {$offset}",
            $params
        );
        foreach ($rows as &$r) {
            $r['details'] = $r['details'] === null ? null : json_decode($r['details'], true);
            $r['created_at'] = UserRepository::utc($r['created_at']);
        }
        return ['logs' => $rows, 'pagination' => ['page' => $page, 'per_page' => $perPage, 'total' => $total, 'total_pages' => (int) ceil($total / $perPage)]];
    }
}
