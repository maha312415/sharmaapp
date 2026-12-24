<?php
declare(strict_types=1);

namespace VS\Services;

use DateTimeImmutable;
use DateTimeZone;
use PDOException;
use VS\Config\Config;
use VS\Database\Connection;
use VS\Http\ApiException;
use VS\Http\Request;
use VS\Repositories\EventRepository;
use VS\Validation\EventValidator;
use VS\Validation\Validator;

final class EventService
{
    public function __construct(
        private Connection $db,
        private EventRepository $events,
        private ActivityLogger $logger
    ) {
    }

    public function get(string $id): array
    {
        return $this->db->transaction(
            fn () => $this->events->detail($this->events->find($id) ?? throw ApiException::notFound('Event'))
        );
    }

    public function create(Request $request): array
    {
        $in = $request->json();
        $data = EventValidator::validate($in, false);
        $uid = $this->uid($in['event_uid'] ?? null);

        try {
            return $this->db->transaction(function () use ($request, $data, $uid): array {
                $this->checkCatalog($data['food_items']);
                $e = $data['event'];
                $this->db->run(
                    'INSERT INTO events (event_uid, event_code, customer_name, customer_phone, event_location,
                                         event_date, event_time, notes, veg_count, non_veg_count, created_by)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [$uid, 'TMP-' . bin2hex(random_bytes(10)), $e['customer_name'], $e['customer_phone'],
                     $e['event_location'], $e['event_date'], $e['event_time'], $e['notes'],
                     $data['counts']['veg_count'] ?? null, $data['counts']['non_veg_count'] ?? null, $request->user['id']]
                );
                $id = $this->db->lastId();
                $year = (new DateTimeImmutable('now', new DateTimeZone(Config::get('APP_TIMEZONE', 'Asia/Kolkata'))))->format('Y');
                $this->db->run('UPDATE events SET event_code = ? WHERE id = ?', [sprintf('VS-%s-%06d', $year, $id), $id]);
                $this->events->replaceChildren($id, $data['food_items'], $data['staff']);
                $this->logger->log($request, 'event.create', 'event', $id);
                return $this->events->detail($this->events->find((string) $id));
            });
        } catch (PDOException $ex) {
            if (($ex->errorInfo[1] ?? 0) === 1062 && str_contains($ex->getMessage(), 'uq_events_uid')) {
                throw new ApiException(409, 'EVENT_EXISTS', 'This event has already been saved.', ['event_uid' => $uid]);
            }
            throw $ex;
        }
    }

    public function update(Request $request, string $id): array
    {
        $in = $request->json();
        $data = EventValidator::validate($in, true);
        $v = new Validator();
        $version = $v->int($in['row_version'] ?? null, 'row_version', 1, PHP_INT_MAX);
        $v->check();

        return $this->db->transaction(function () use ($request, $id, $data, $version): array {
            $current = $this->events->find($id, true) ?? throw ApiException::notFound('Event');
            if ($request->user['role'] !== 'admin' && (int) $current['created_by'] !== (int) $request->user['id']) {
                throw ApiException::forbidden('Staff can edit only the events they created.');
            }
            if ((int) $current['row_version'] !== $version) {
                throw new ApiException(409, 'VERSION_CONFLICT', 'This event was changed by someone else. Reload and try again.',
                    ['current_row_version' => (int) $current['row_version']]);
            }
            $this->checkCatalog($data['food_items']);
            $e = $data['event'];
            $eventId = (int) $current['id'];
            // A count that was not sent keeps its stored value; an explicit null clears it.
            $counts = $data['counts'] + ['veg_count' => $current['veg_count'], 'non_veg_count' => $current['non_veg_count']];
            $this->db->run(
                'UPDATE events SET customer_name = ?, customer_phone = ?, event_location = ?, event_date = ?,
                        event_time = ?, notes = ?, veg_count = ?, non_veg_count = ?, updated_by = ?, updated_at = UTC_TIMESTAMP(), row_version = row_version + 1
                  WHERE id = ?',
                [$e['customer_name'], $e['customer_phone'], $e['event_location'], $e['event_date'],
                 $e['event_time'], $e['notes'], $counts['veg_count'], $counts['non_veg_count'], $request->user['id'], $eventId]
            );
            $this->events->replaceChildren($eventId, $data['food_items'], $data['staff']);
            $this->logger->log($request, 'event.update', 'event', $eventId, ['row_version' => $version + 1]);
            return $this->events->detail($this->events->find((string) $eventId));
        });
    }

    /** Soft delete; the route is restricted to administrators. */
    public function delete(Request $request, string $id): array
    {
        return $this->db->transaction(function () use ($request, $id): array {
            $event = $this->events->find($id, true) ?? throw ApiException::notFound('Event');
            $this->db->run(
                'UPDATE events SET deleted_at = UTC_TIMESTAMP(), deleted_by = ?, row_version = row_version + 1 WHERE id = ?',
                [$request->user['id'], $event['id']]
            );
            $this->logger->log($request, 'event.delete', 'event', (int) $event['id'], ['event_code' => $event['event_code']]);
            return ['deleted' => true, 'id' => (int) $event['id']];
        });
    }

    private function uid(mixed $given): string
    {
        if ($given === null) {
            $b = random_bytes(16);
            $b[6] = chr((ord($b[6]) & 0x0f) | 0x40);
            $b[8] = chr((ord($b[8]) & 0x3f) | 0x80);
            return vsprintf('%s%s-%s-%s-%s-%s%s%s', str_split(bin2hex($b), 4));
        }
        if (!is_string($given) || !preg_match('/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iD', $given)) {
            throw ApiException::invalid(['event_uid' => 'Must be a UUID.']);
        }
        return strtolower($given);
    }

    private function checkCatalog(array $food): void
    {
        foreach ($food as $row) {
            if ($row['catalog_item_id'] !== null
                && !$this->db->value('SELECT id FROM food_catalog WHERE id = ?', [$row['catalog_item_id']])) {
                throw ApiException::invalid([$row['field'] . '.catalog_item_id' => 'Unknown food catalogue item.']);
            }
        }
    }
}
