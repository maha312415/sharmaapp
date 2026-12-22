<?php
declare(strict_types=1);

namespace VS\Config;

use RuntimeException;

/** Settings from backend/.env; real environment variables take priority. */
final class Config
{
    private static ?array $values = null;

    public static function load(): void
    {
        $path = getenv('VS_ENV_FILE') ?: ($_SERVER['VS_ENV_FILE'] ?? dirname(__DIR__, 2) . '/.env');
        self::$values = [];
        if (!is_file($path)) {
            return;
        }
        foreach (file($path, FILE_IGNORE_NEW_LINES) ?: [] as $line) {
            $line = trim($line);
            if ($line === '' || $line[0] === '#' || !str_contains($line, '=')) {
                continue;
            }
            [$key, $value] = array_map('trim', explode('=', $line, 2));
            if (strlen($value) >= 2 && ($value[0] === '"' || $value[0] === "'") && str_ends_with($value, $value[0])) {
                $value = substr($value, 1, -1); // quoted: kept exactly (use quotes if a value contains " #")
            } else {
                $value = trim((string) preg_replace('/\s+#.*$/', '', $value)); // trailing comment
            }
            self::$values[$key] = $value;
        }
    }

    public static function get(string $key, ?string $default = null): ?string
    {
        if (self::$values === null) {
            self::load();
        }
        $env = getenv($key);
        if ($env !== false && $env !== '') {
            return $env;
        }
        $value = self::$values[$key] ?? '';
        return $value !== '' ? $value : $default;
    }

    public static function require(string $key): string
    {
        return self::get($key) ?? throw new RuntimeException("Missing required setting: {$key}");
    }

    public static function int(string $key, int $default): int
    {
        return (int) (self::get($key) ?? $default);
    }

    public static function bool(string $key, bool $default = false): bool
    {
        $value = self::get($key);
        return $value === null ? $default : filter_var($value, FILTER_VALIDATE_BOOLEAN);
    }
}
