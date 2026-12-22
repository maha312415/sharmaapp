<?php
declare(strict_types=1);

namespace VS\Http;

final class Response
{
    public static function json(mixed $data, int $status = 200): void
    {
        self::send(['success' => true, 'data' => $data], $status);
    }

    public static function error(ApiException $e): void
    {
        foreach ($e->headers as $name => $value) {
            header("{$name}: {$value}");
        }
        self::send([
            'success' => false,
            'error' => ['code' => $e->errorCode, 'message' => $e->getMessage()] + $e->extra,
        ], $e->status);
    }

    private static function send(array $payload, int $status): void
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(
            $payload,
            JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP | JSON_INVALID_UTF8_SUBSTITUTE | JSON_THROW_ON_ERROR
        );
    }
}
