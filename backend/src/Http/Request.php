<?php
declare(strict_types=1);

namespace VS\Http;

use VS\Config\Config;

final class Request
{
    private const MAX_JSON_BYTES = 262144;

    /** The authenticated user row, set by the auth middleware. */
    public ?array $user = null;
    public ?int $sessionId = null;
    public array $params = [];
    private ?array $body = null;

    public function method(): string
    {
        return $_SERVER['REQUEST_METHOD'] ?? 'GET';
    }

    /** Path such as /api/events, independent of the folder the API is installed in. */
    public function path(): string
    {
        $path = rawurldecode((string) parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH));
        $script = str_replace('\\', '/', $_SERVER['SCRIPT_NAME'] ?? '');
        if (str_ends_with($script, '/index.php')) {
            $base = substr($script, 0, -strlen('/index.php'));
            if ($base !== '' && str_starts_with($path, $base . '/')) {
                $path = substr($path, strlen($base));
            }
            if (str_starts_with($path, '/index.php/')) {
                $path = substr($path, strlen('/index.php'));
            }
        }
        return rtrim($path, '/') ?: '/';
    }

    public function query(string $key): ?string
    {
        $value = $_GET[$key] ?? null;
        if ($value === null) {
            return null;
        }
        if (!is_string($value) || !mb_check_encoding($value, 'UTF-8')) {
            throw ApiException::invalid([$key => 'Must be a single text value.']);
        }
        $value = trim($value);
        return $value === '' ? null : $value;
    }

    public function json(): array
    {
        if ($this->body !== null) {
            return $this->body;
        }
        $type = strtolower($_SERVER['CONTENT_TYPE'] ?? '');
        if (!str_starts_with($type, 'application/json')) {
            throw new ApiException(415, 'UNSUPPORTED_MEDIA_TYPE', 'Send the request body as application/json.');
        }
        $raw = (string) file_get_contents('php://input', false, null, 0, self::MAX_JSON_BYTES + 1);
        if (strlen($raw) > self::MAX_JSON_BYTES) {
            throw new ApiException(413, 'PAYLOAD_TOO_LARGE', 'Request body is too large.');
        }
        $data = json_decode($raw, true, 16);
        if (!is_array($data) || ($data !== [] && array_is_list($data))) {
            throw new ApiException(400, 'INVALID_JSON', 'The request body must be a JSON object.');
        }
        return $this->body = $data;
    }

    public function bearerToken(): ?string
    {
        $header = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
        return preg_match('/^Bearer\s+([a-f0-9]{64})$/i', $header, $m) ? strtolower($m[1]) : null;
    }

    public function ip(): string
    {
        $ip = $_SERVER['REMOTE_ADDR'] ?? '0.0.0.0';
        if (Config::bool('TRUST_PROXY') && !empty($_SERVER['HTTP_X_FORWARDED_FOR'])) {
            // The right-most entry is the one added by our own proxy.
            $parts = explode(',', $_SERVER['HTTP_X_FORWARDED_FOR']);
            $candidate = trim(end($parts));
            if (filter_var($candidate, FILTER_VALIDATE_IP)) {
                $ip = $candidate;
            }
        }
        return substr($ip, 0, 45);
    }

    public function userAgent(): string
    {
        return mb_substr(mb_scrub($_SERVER['HTTP_USER_AGENT'] ?? ''), 0, 255);
    }

    public function isHttps(): bool
    {
        if (!empty($_SERVER['HTTPS']) && strtolower($_SERVER['HTTPS']) !== 'off') {
            return true;
        }
        return Config::bool('TRUST_PROXY')
            && strtolower($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https';
    }
}
