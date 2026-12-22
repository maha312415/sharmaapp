<?php
declare(strict_types=1);

namespace VS\Database;

use PDO;
use PDOException;
use PDOStatement;
use Throwable;
use VS\Config\Config;

final class Connection
{
    private PDO $pdo;

    public function __construct()
    {
        $dsn = sprintf(
            'mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4',
            Config::get('DB_HOST', '127.0.0.1'),
            Config::int('DB_PORT', 3306),
            Config::require('DB_NAME')
        );
        $this->pdo = new PDO($dsn, Config::require('DB_USER'), Config::get('DB_PASS', ''), [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
        // UTC timestamps and strict mode, as required by schema.sql.
        $this->pdo->exec("SET time_zone = '+00:00', SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION'");
    }

    public function run(string $sql, array $params = []): PDOStatement
    {
        $statement = $this->pdo->prepare($sql);
        $statement->execute(array_map(static fn ($v) => is_bool($v) ? (int) $v : $v, $params));
        return $statement;
    }

    public function one(string $sql, array $params = []): ?array
    {
        return $this->run($sql, $params)->fetch() ?: null;
    }

    public function all(string $sql, array $params = []): array
    {
        return $this->run($sql, $params)->fetchAll();
    }

    public function value(string $sql, array $params = []): mixed
    {
        $value = $this->run($sql, $params)->fetchColumn();
        return $value === false ? null : $value;
    }

    public function lastId(): int
    {
        return (int) $this->pdo->lastInsertId();
    }

    /** Runs $work in a transaction, retrying if MySQL reports a deadlock. */
    public function transaction(callable $work): mixed
    {
        for ($attempt = 1; ; $attempt++) {
            $this->pdo->beginTransaction();
            try {
                $result = $work();
                $this->pdo->commit();
                return $result;
            } catch (Throwable $e) {
                if ($this->pdo->inTransaction()) {
                    $this->pdo->rollBack();
                }
                $deadlock = $e instanceof PDOException && ($e->errorInfo[1] ?? 0) === 1213;
                if (!$deadlock || $attempt >= 3) {
                    throw $e;
                }
                usleep(random_int(10000, 60000));
            }
        }
    }
}
