<?php
declare(strict_types=1);

namespace VS\Http;

use RuntimeException;

final class ApiException extends RuntimeException
{
    public function __construct(
        public int $status,
        public string $errorCode,
        string $message,
        public array $extra = [],
        public array $headers = []
    ) {
        parent::__construct($message);
    }

    public static function invalid(array $fields): self
    {
        return new self(422, 'VALIDATION_FAILED', 'Some fields are invalid.', ['fields' => $fields]);
    }

    public static function notFound(string $what = 'Resource'): self
    {
        return new self(404, 'NOT_FOUND', "{$what} not found.");
    }

    public static function forbidden(string $message = 'You do not have permission for this action.'): self
    {
        return new self(403, 'FORBIDDEN', $message);
    }
}
