<?php
declare(strict_types=1);

namespace VS\Validation;

use DateTimeImmutable;
use VS\Http\ApiException;

/** Collects field errors so the app can show all of them at once. */
final class Validator
{
    private array $errors = [];

    public function fail(string $field, string $message): void
    {
        $this->errors[$field] ??= $message;
    }

    public function check(): void
    {
        if ($this->errors !== []) {
            throw ApiException::invalid($this->errors);
        }
    }

    public function text(mixed $value, string $field, int $max, bool $required = false, bool $multiline = false): ?string
    {
        if ($value === null || $value === '') {
            if ($required) {
                $this->fail($field, 'This field is required.');
            }
            return null;
        }
        if (!is_string($value) || !mb_check_encoding($value, 'UTF-8')) {
            $this->fail($field, 'Must be text.');
            return null;
        }
        // Strip control characters. Zero-width joiners (used in Tamil) are kept.
        $pattern = $multiline ? '/[^\P{Cc}\n\t]/u' : '/\p{Cc}/u';
        $value = trim((string) preg_replace($pattern, '', str_replace("\r\n", "\n", $value)));
        if ($value === '') {
            if ($required) {
                $this->fail($field, 'This field is required.');
            }
            return null;
        }
        if (mb_strlen($value) > $max) {
            $this->fail($field, "Must be at most {$max} characters.");
        }
        return $value;
    }

    public function phone(mixed $value, string $field, bool $required = false): ?string
    {
        if (is_string($value)) {
            $value = preg_replace('/[\s()-]+/', '', $value);
        }
        $value = $this->text($value, $field, 30, $required);
        if ($value !== null && !preg_match('/^\+?[0-9]{10,14}$/D', $value)) {
            $this->fail($field, 'Enter 10 to 14 digits, optionally starting with +.');
        }
        return $value;
    }

    public function date(mixed $value, string $field): ?string
    {
        if (is_string($value)) {
            $date = DateTimeImmutable::createFromFormat('!Y-m-d', $value);
            if ($date && $date->format('Y-m-d') === $value && $value >= '2000-01-01' && $value <= '2100-12-31') {
                return $value;
            }
        }
        $this->fail($field, 'Enter a real date as YYYY-MM-DD (2000 to 2100).');
        return null;
    }

    public function time(mixed $value, string $field): ?string
    {
        if (is_string($value) && preg_match('/^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/D', $value)) {
            return strlen($value) === 5 ? $value . ':00' : $value;
        }
        $this->fail($field, 'Enter a 24-hour time as HH:MM.');
        return null;
    }

    public function int(mixed $value, string $field, int $min, int $max): ?int
    {
        if ((is_int($value) || (is_string($value) && preg_match('/^\d{1,10}$/D', $value)))
            && (int) $value >= $min && (int) $value <= $max) {
            return (int) $value;
        }
        $this->fail($field, "Must be a whole number from {$min} to {$max}.");
        return null;
    }

    public function bool(mixed $value, string $field): ?bool
    {
        if (is_bool($value)) {
            return $value;
        }
        $this->fail($field, 'Must be true or false.');
        return null;
    }

    public function username(mixed $value, string $field = 'username'): ?string
    {
        $value = $this->text($value, $field, 50, true);
        if ($value !== null && !preg_match('/^[A-Za-z0-9._-]{3,50}$/D', $value)) {
            $this->fail($field, 'Use 3 to 50 letters, digits, dots, dashes or underscores.');
        }
        return $value;
    }

    public function password(mixed $value, string $field, string $username = ''): ?string
    {
        if (!is_string($value) || $value === '') {
            $this->fail($field, 'This field is required.');
            return null;
        }
        if (mb_strlen($value) < 8) {
            $this->fail($field, 'Use at least 8 characters.');
        } elseif (strlen($value) > 72 || str_contains($value, "\0")) {
            $this->fail($field, 'Password is too long (72 bytes maximum).');
        } elseif (!preg_match('/\p{L}/u', $value) || !preg_match('/\d/', $value)) {
            $this->fail($field, 'Include at least one letter and one number.');
        } elseif ($username !== '' && strcasecmp($value, $username) === 0) {
            $this->fail($field, 'Password must differ from the username.');
        }
        return $value;
    }
}
