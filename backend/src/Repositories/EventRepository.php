<?php
declare(strict_types=1);

namespace VS\Repositories;

use VS\Database\Connection;
use VS\Validation\EventValidator;

final class EventRepository
{
    public function __construct(private Connection $db)
    {
    }

    /** $id is the numeric id or the event_uid. Soft-deleted events are never returned. */
    public function find(string $id, bool $lock = false): ?array
    {
        $column = ctype_digit($id) ? 'id' : 'event_uid';
        return $this->db->one(
            "SELECT * FROM events WHERE {$column} = ? AND deleted_at IS NULL" . ($lock ? ' FOR UPDATE' : ''),
            [$id]
        );
    }

    public function detail(array $event): array
    {
        $id = (int) $event['id'];
        $names = $this->db->one(
            'SELECT (SELECT full_name FROM users WHERE id = ?) AS creator, (SELECT full_name FROM users WHERE id = ?) AS editor',
            [$event['created_by'], $event['updated_by']]
        );
        $food = $this->db->all(
            'SELECT row_no, catalog_item_id, item_name, quantity, notes FROM event_food_items WHERE event_id = ? ORDER BY row_no',
            [$id]
        );
        $staff = $this->db->all(
            'SELECT staff_type, name_or_count, contact_number FROM event_staff WHERE event_id = ? AND staff_type IN ('
                . self::activeStaffSql() . ') ORDER BY staff_type',
            [$id, ...EventValidator::STAFF_TYPES]
        );
        // Records saved before Veg / Non-Veg hold one unsplit "persons" entry. It is shown, never rewritten.
        $legacyPersons = $this->db->one(
            "SELECT name_or_count, contact_number FROM event_staff WHERE event_id = ? AND staff_type = 'persons'",
            [$id]
        );
        $pdf = $this->db->one(
            'SELECT version, file_name, file_size, sha256 FROM event_pdfs WHERE event_id = ? AND is_current = 1',
            [$id]
        );
        return [
            'id' => $id,
            'event_uid' => $event['event_uid'],
            'event_code' => $event['event_code'],
            'customer_name' => $event['customer_name'],
            'customer_phone' => $event['customer_phone'],
            'event_location' => $event['event_location'],
            'event_date' => $event['event_date'],
            'event_time' => substr($event['event_time'], 0, 5),
            'notes' => $event['notes'],
            'veg_count' => $event['veg_count'] === null ? null : (int) $event['veg_count'],
            'non_veg_count' => $event['non_veg_count'] === null ? null : (int) $event['non_veg_count'],
            'row_version' => (int) $event['row_version'],
            'created_by' => (int) $event['created_by'],
            'created_by_name' => $names['creator'],
            'updated_by' => $event['updated_by'] === null ? null : (int) $event['updated_by'],
            'updated_by_name' => $names['editor'],
            'created_at' => UserRepository::utc($event['created_at']),
            'updated_at' => UserRepository::utc($event['updated_at']),
            'food_items' => $food,
            'staff' => $staff,
            'legacy_persons' => $legacyPersons ?: null,
            'current_pdf' => $pdf,
        ];
    }

    public function replaceChildren(int $eventId, array $food, array $staff): void
    {
        $this->db->run('DELETE FROM event_food_items WHERE event_id = ?', [$eventId]);
        // Only the two active types are replaced. Rows of retired types stay as stored history.
        $this->db->run(
            'DELETE FROM event_staff WHERE event_id = ? AND staff_type IN (' . self::activeStaffSql() . ')',
            [$eventId, ...EventValidator::STAFF_TYPES]
        );
        foreach ($food as $r) {
            $this->db->run(
                'INSERT INTO event_food_items (event_id, row_no, catalog_item_id, item_name, quantity, notes) VALUES (?, ?, ?, ?, ?, ?)',
                [$eventId, $r['row_no'], $r['catalog_item_id'], $r['item_name'], $r['quantity'], $r['notes']]
            );
        }
        foreach ($staff as $r) {
            $this->db->run(
                'INSERT INTO event_staff (event_id, staff_type, name_or_count, contact_number) VALUES (?, ?, ?, ?)',
                [$eventId, $r['staff_type'], $r['name_or_count'], $r['contact_number']]
            );
        }
    }

    private static function activeStaffSql(): string
    {
        return implode(', ', array_fill(0, count(EventValidator::STAFF_TYPES), '?'));
    }

    /**
     * Lists from v_event_list (which already hides soft-deleted events).
     * $where holds fixed SQL fragments only; all user values are in $params.
     */
    public function list(array $where, array $params, string $sort, int $page, int $perPage): array
    {
        $sql = $where === [] ? '' : ' WHERE ' . implode(' AND ', $where);
        $total = (int) $this->db->value('SELECT COUNT(*) FROM v_event_list' . $sql, $params);
        $dir = $sort === 'oldest' ? 'ASC' : 'DESC';
        $offset = ($page - 1) * $perPage; // validated integers
        $rows = $this->db->all(
            "SELECT * FROM v_event_list{$sql} ORDER BY event_date {$dir}, event_time {$dir}, id {$dir} LIMIT {$perPage} OFFSET {$offset}",
            $params
        );
        $events = array_map(static fn (array $r): array => [
            'id' => (int) $r['id'],
            'event_uid' => $r['event_uid'],
            'event_code' => $r['event_code'],
            'customer_name' => $r['customer_name'],
            'customer_phone' => $r['customer_phone'],
            'event_location' => $r['event_location'],
            'event_date' => $r['event_date'],
            'event_time' => substr($r['event_time'], 0, 5),
            'created_by' => (int) $r['created_by'],
            'created_by_name' => $r['created_by_name'],
            'created_at' => UserRepository::utc($r['created_at']),
            'updated_at' => UserRepository::utc($r['updated_at']),
            'food_item_count' => (int) $r['food_item_count'],
            'has_pdf' => $r['current_pdf_id'] !== null,
        ], $rows);

        return [
            'events' => $events,
            'pagination' => ['page' => $page, 'per_page' => $perPage, 'total' => $total, 'total_pages' => (int) ceil($total / $perPage)],
        ];
    }
}
