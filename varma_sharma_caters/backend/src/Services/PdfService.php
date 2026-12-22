<?php
declare(strict_types=1);

namespace VS\Services;

use finfo;
use RuntimeException;
use Throwable;
use VS\Config\Config;
use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Http\Request;
use VS\Repositories\EventRepository;
use VS\Repositories\UserRepository;

/** Generated event PDFs, stored outside the web root with random file names. */
final class PdfService
{
    public function __construct(
        private Connection $db,
        private EventRepository $events,
        private ActivityLogger $logger
    ) {
    }

    public static function maxBytes(): int
    {
        return max(1024, Config::int('PDF_MAX_BYTES', 5 * 1024 * 1024));
    }

    private function root(): string
    {
        $path = Config::get('STORAGE_PATH') ?? dirname(__DIR__, 2) . '/storage/pdfs';
        if (!is_dir($path) && !mkdir($path, 0750, true) && !is_dir($path)) {
            throw new RuntimeException('PDF storage directory cannot be created.');
        }
        $real = realpath($path);
        $public = realpath(dirname(__DIR__, 2) . '/public');
        if ($real === false || str_starts_with($real . DIRECTORY_SEPARATOR, $public . DIRECTORY_SEPARATOR)) {
            throw new RuntimeException('PDF storage must be outside the public folder.');
        }
        return $real;
    }

    public function upload(Request $request, string $eventId): array
    {
        $this->events->find($eventId) ?? throw ApiException::notFound('Event'); // 404 before any file checks
        $tooLarge = new ApiException(413, 'FILE_TOO_LARGE', 'The PDF is larger than ' . self::maxBytes() . ' bytes.');
        $file = $_FILES['pdf'] ?? null;
        // PHP discards the whole body when post_max_size is exceeded.
        if ($file === null && (int) ($_SERVER['CONTENT_LENGTH'] ?? 0) > self::maxBytes()) {
            throw $tooLarge;
        }
        if (!is_array($file) || is_array($file['error'])) {
            throw ApiException::invalid(['pdf' => 'Attach one PDF file in the multipart field "pdf".']);
        }
        if (in_array($file['error'], [UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE], true) || $file['size'] > self::maxBytes()) {
            throw $tooLarge;
        }
        if ($file['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($file['tmp_name'])) {
            throw ApiException::invalid(['pdf' => 'The upload did not complete. Try again.']);
        }
        $tmp = $file['tmp_name'];
        $size = (int) filesize($tmp);
        $head = (string) file_get_contents($tmp, false, null, 0, 5);
        $tail = (string) file_get_contents($tmp, false, null, max(0, $size - 1024));
        if ($head !== '%PDF-' || !str_contains($tail, '%%EOF') || (new finfo(FILEINFO_MIME_TYPE))->file($tmp) !== 'application/pdf') {
            throw ApiException::invalid(['pdf' => 'The file is not a valid PDF.']);
        }
        $sha = hash_file('sha256', $tmp);
        $claimed = $_POST['sha256'] ?? null;
        if ($claimed !== null && (!is_string($claimed) || !hash_equals($sha, strtolower($claimed)))) {
            throw ApiException::invalid(['sha256' => 'Checksum does not match the uploaded file.']);
        }
        $expected = $_POST['row_version'] ?? null;

        $moved = null;
        try {
            return $this->db->transaction(function () use ($request, $eventId, $tmp, $size, $sha, $expected, &$moved): array {
                // The event row lock serialises version numbering.
                $event = $this->events->find($eventId, true) ?? throw ApiException::notFound('Event');
                if ($expected !== null && (string) $expected !== (string) $event['row_version']) {
                    throw new ApiException(409, 'VERSION_CONFLICT', 'The event changed after this PDF was generated.',
                        ['current_row_version' => (int) $event['row_version']]);
                }
                $version = 1 + (int) $this->db->value('SELECT COALESCE(MAX(version), 0) FROM event_pdfs WHERE event_id = ?', [$event['id']]);
                $relative = gmdate('Y/m') . '/' . bin2hex(random_bytes(16)) . '.pdf';
                $target = $this->root() . '/' . $relative;
                if (!is_dir(dirname($target)) && !mkdir(dirname($target), 0750, true) && !is_dir(dirname($target))) {
                    throw new RuntimeException('Cannot create the PDF folder.');
                }
                if ($moved === null) {
                    if (!move_uploaded_file($tmp, $target)) {
                        throw new RuntimeException('Cannot store the PDF.');
                    }
                } elseif (!rename($moved, $target)) { // transaction retry
                    throw new RuntimeException('Cannot store the PDF.');
                }
                $moved = $target;
                @chmod($target, 0640);
                $name = "{$event['event_code']}-v{$version}.pdf";
                $this->db->run('UPDATE event_pdfs SET is_current = 0 WHERE event_id = ?', [$event['id']]);
                $this->db->run(
                    'INSERT INTO event_pdfs (event_id, version, file_path, file_name, file_size, sha256, is_current, generated_by)
                     VALUES (?, ?, ?, ?, ?, ?, 1, ?)',
                    [$event['id'], $version, $relative, $name, $size, $sha, $request->user['id']]
                );
                $this->logger->log($request, 'pdf.upload', 'event', (int) $event['id'], ['version' => $version]);
                return ['event_id' => (int) $event['id'], 'version' => $version, 'file_name' => $name,
                        'file_size' => $size, 'sha256' => $sha, 'is_current' => true];
            });
        } catch (Throwable $e) {
            if ($moved !== null && is_file($moved)) {
                unlink($moved);
            }
            throw $e;
        }
    }

    public function versions(string $eventId): array
    {
        $event = $this->events->find($eventId) ?? throw ApiException::notFound('Event');
        $rows = $this->db->all(
            'SELECT p.version, p.file_name, p.file_size, p.sha256, p.is_current, p.created_at, u.full_name AS generated_by_name
               FROM event_pdfs p JOIN users u ON u.id = p.generated_by WHERE p.event_id = ? ORDER BY p.version DESC',
            [$event['id']]
        );
        foreach ($rows as &$r) {
            $r['is_current'] = (bool) $r['is_current'];
            $r['created_at'] = UserRepository::utc($r['created_at']);
        }
        return ['versions' => $rows];
    }

    public function verify(Request $request, string $eventId, string $version): array
    {
        [$row, $path] = $this->locate($eventId, $version);
        $actual = $path === null ? null : (hash_file('sha256', $path) ?: null);
        $ok = $actual !== null && hash_equals($row['sha256'], $actual);
        if (!$ok) {
            $this->logger->log($request, 'pdf.integrity_failed', 'event', (int) $row['event_id'], ['version' => (int) $row['version']]);
        }
        return ['version' => (int) $row['version'], 'valid' => $ok, 'file_exists' => $path !== null,
                'expected_sha256' => $row['sha256'], 'actual_sha256' => $actual];
    }

    /** Sends the file; refuses if it no longer matches its recorded SHA-256. */
    public function stream(Request $request, string $eventId, string $version, bool $download): void
    {
        [$row, $path] = $this->locate($eventId, $version);
        $bytes = $path === null ? false : file_get_contents($path);
        if ($bytes === false || !hash_equals($row['sha256'], hash('sha256', $bytes))) {
            $this->logger->log($request, 'pdf.integrity_failed', 'event', (int) $row['event_id'], ['version' => (int) $row['version']]);
            throw new ApiException(500, 'PDF_INTEGRITY_ERROR', 'The stored PDF is missing or damaged.');
        }
        header('Content-Type: application/pdf');
        header('Content-Length: ' . strlen($bytes));
        header('Content-Disposition: ' . ($download ? 'attachment' : 'inline') . '; filename="' . $row['file_name'] . '"');
        header('X-Content-SHA256: ' . $row['sha256']);
        echo $bytes;
    }

    private function locate(string $eventId, string $version): array
    {
        $event = $this->events->find($eventId) ?? throw ApiException::notFound('Event');
        $row = $version === 'current'
            ? $this->db->one('SELECT * FROM event_pdfs WHERE event_id = ? AND is_current = 1', [$event['id']])
            : $this->db->one('SELECT * FROM event_pdfs WHERE event_id = ? AND version = ?', [$event['id'], (int) $version]);
        $row ?? throw ApiException::notFound('PDF');
        clearstatcache(true); // realpath() may otherwise remember a file that was deleted
        $root = $this->root();
        $path = realpath($root . '/' . $row['file_path']);
        // Refuse anything that resolves outside the storage folder, or that is not a file.
        if ($path === false || !str_starts_with($path, $root . DIRECTORY_SEPARATOR) || !is_file($path)) {
            $path = null;
        }
        return [$row, $path];
    }
}
