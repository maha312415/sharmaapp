<?php
declare(strict_types=1);

namespace VS\Validation;

/** Validates the event form: details, person counts, the 20-row food table and the staff block. */
final class EventValidator
{
    public const MAX_FOOD_ROWS = 20;
    public const STAFF_TYPES = ['service_students', 'cleaning'];
    /** Person counts on the events table. NULL means the category is not selected. */
    public const COUNT_FIELDS = ['veg_count', 'non_veg_count'];
    public const MAX_PERSONS = 100000;

    public static function validate(array $in, bool $isUpdate): array
    {
        $v = new Validator();
        $event = [
            'customer_name' => $v->text($in['customer_name'] ?? null, 'customer_name', 120, true),
            'customer_phone' => $v->phone($in['customer_phone'] ?? null, 'customer_phone', true),
            'event_location' => $v->text($in['event_location'] ?? null, 'event_location', 255, true),
            'event_date' => $v->date($in['event_date'] ?? null, 'event_date'),
            'event_time' => $v->time($in['event_time'] ?? null, 'event_time'),
            'notes' => $v->text($in['notes'] ?? null, 'notes', 2000, false, true),
        ];

        // An update replaces the whole form, so a missing table must not silently erase rows.
        foreach (['food_items', 'staff'] as $key) {
            if ($isUpdate && !array_key_exists($key, $in)) {
                $v->fail($key, 'This field is required when updating (send [] to clear it).');
            }
        }

        // Only keys that were sent are returned, so an update that omits one keeps the stored value.
        $counts = [];
        foreach (self::COUNT_FIELDS as $key) {
            if (array_key_exists($key, $in)) {
                $counts[$key] = $in[$key] === null ? null : $v->int($in[$key], $key, 1, self::MAX_PERSONS);
            }
        }

        $food = self::food($v, $in['food_items'] ?? []);
        $staff = self::staff($v, $in['staff'] ?? []);
        $v->check();

        return ['event' => $event, 'counts' => $counts, 'food_items' => $food, 'staff' => $staff];
    }

    private static function food(Validator $v, mixed $rows): array
    {
        if (!is_array($rows) || !array_is_list($rows)) {
            $v->fail('food_items', 'Must be a list.');
            return [];
        }
        if (count($rows) > self::MAX_FOOD_ROWS) {
            $v->fail('food_items', 'The form holds at most ' . self::MAX_FOOD_ROWS . ' food rows.');
            return [];
        }
        $out = [];
        $used = [];
        foreach ($rows as $i => $row) {
            $f = "food_items.{$i}";
            if (!is_array($row)) {
                $v->fail($f, 'Must be an object.');
                continue;
            }
            $name = $v->text($row['item_name'] ?? null, "{$f}.item_name", 150);
            $quantity = $v->text($row['quantity'] ?? null, "{$f}.quantity", 50);
            $notes = $v->text($row['notes'] ?? null, "{$f}.notes", 255);
            if ($name === null) {
                if ($quantity !== null || $notes !== null) {
                    $v->fail("{$f}.item_name", 'Enter the food item for this row.');
                }
                continue; // an empty form row
            }
            $rowNo = $v->int($row['row_no'] ?? $i + 1, "{$f}.row_no", 1, self::MAX_FOOD_ROWS);
            if ($rowNo === null) {
                continue;
            }
            if (isset($used[$rowNo])) {
                $v->fail("{$f}.row_no", 'Row number is used twice.');
            }
            $used[$rowNo] = true;
            $catalogId = isset($row['catalog_item_id'])
                ? $v->int($row['catalog_item_id'], "{$f}.catalog_item_id", 1, PHP_INT_MAX)
                : null;
            $out[] = ['row_no' => $rowNo, 'catalog_item_id' => $catalogId, 'item_name' => $name,
                      'quantity' => $quantity, 'notes' => $notes, 'field' => $f];
        }
        return $out;
    }

    private static function staff(Validator $v, mixed $rows): array
    {
        if (!is_array($rows) || !array_is_list($rows) || count($rows) > count(self::STAFF_TYPES)) {
            $v->fail('staff', 'Must be a list with at most one entry for each of the two staff types.');
            return [];
        }
        $out = [];
        $used = [];
        foreach ($rows as $i => $row) {
            $f = "staff.{$i}";
            $type = is_array($row) ? ($row['staff_type'] ?? null) : null;
            if (!is_string($type) || !in_array($type, self::STAFF_TYPES, true)) {
                $v->fail("{$f}.staff_type", 'Must be one of: ' . implode(', ', self::STAFF_TYPES) . '.');
                continue;
            }
            if (isset($used[$type])) {
                $v->fail("{$f}.staff_type", 'Staff type is listed twice.');
                continue;
            }
            $used[$type] = true;
            $value = $row['name_or_count'] ?? null;
            $value = $v->text(is_int($value) ? (string) $value : $value, "{$f}.name_or_count", 100);
            $contact = $v->phone($row['contact_number'] ?? null, "{$f}.contact_number");
            if ($value !== null || $contact !== null) {
                $out[] = ['staff_type' => $type, 'name_or_count' => $value, 'contact_number' => $contact];
            }
        }
        return $out;
    }
}
