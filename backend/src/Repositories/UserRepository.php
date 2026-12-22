<?php
declare(strict_types=1);

namespace VS\Repositories;

use VS\Database\Connection;

final class UserRepository
{
    public function __construct(private Connection $db)
    {
    }

    public function find(int $id, bool $lock = false): ?array
    {
        return $this->db->one('SELECT * FROM users WHERE id = ? AND deleted_at IS NULL' . ($lock ? ' FOR UPDATE' : ''), [$id]);
    }

    public function findByUsername(string $username, bool $lock = false): ?array
    {
        return $this->db->one('SELECT * FROM users WHERE username = ? AND deleted_at IS NULL' . ($lock ? ' FOR UPDATE' : ''), [$username]);
    }

    public function setPassword(int $id, string $password, bool $mustChange): void
    {
        $this->db->run(
            'UPDATE users SET password_hash = ?, must_change_password = ?, password_changed_at = UTC_TIMESTAMP(),
                    failed_login_count = 0, locked_until = NULL WHERE id = ?',
            [password_hash($password, PASSWORD_DEFAULT), $mustChange, $id]
        );
    }

    public function revokeSessions(int $userId, ?int $exceptSessionId = null): void
    {
        $this->db->run(
            'UPDATE user_sessions SET revoked_at = UTC_TIMESTAMP() WHERE user_id = ? AND revoked_at IS NULL AND id <> ?',
            [$userId, $exceptSessionId ?? 0]
        );
    }

    /** Never expose password hashes or lock counters. */
    public static function present(array $u): array
    {
        return [
            'id' => (int) $u['id'],
            'username' => $u['username'],
            'full_name' => $u['full_name'],
            'phone' => $u['phone'],
            'role' => $u['role'],
            'is_active' => (bool) $u['is_active'],
            'must_change_password' => (bool) $u['must_change_password'],
            'last_login_at' => self::utc($u['last_login_at']),
            'created_at' => self::utc($u['created_at']),
        ];
    }

    public static function utc(?string $value): ?string
    {
        return $value === null ? null : str_replace(' ', 'T', $value) . 'Z';
    }
}
