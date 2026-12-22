<?php
declare(strict_types=1);

namespace VS\Services;

use DateTimeImmutable;
use DateTimeZone;
use VS\Config\Config;
use VS\Http\Request;
use VS\Repositories\EventRepository;
use VS\Validation\Validator;

/** Every date filter here uses events.event_date, never created_at. */
final class HistoryService
{
    public function __construct(private EventRepository $events)
    {
    }

    public function all(Request $request): array
    {
        return $this->search($request, null, null);
    }

    public function daily(Request $request): array
    {
        $day = $this->day($request);
        return $this->search($request, $day->format('Y-m-d'), $day->format('Y-m-d'));
    }

    /** Monday to Sunday of the week containing ?date= (default: today in India). */
    public function weekly(Request $request): array
    {
        $monday = $this->day($request)->modify('monday this week');
        return $this->search($request, $monday->format('Y-m-d'), $monday->modify('+6 days')->format('Y-m-d'));
    }

    public function monthly(Request $request): array
    {
        $today = $this->today();
        $v = new Validator();
        $month = $v->int($request->query('month') ?? $today->format('n'), 'month', 1, 12);
        $year = $v->int($request->query('year') ?? $today->format('Y'), 'year', 2000, 2100);
        $v->check();
        $first = new DateTimeImmutable(sprintf('%04d-%02d-01', $year, $month));
        return $this->search($request, $first->format('Y-m-d'), $first->format('Y-m-t'));
    }

    private function today(): DateTimeImmutable
    {
        return new DateTimeImmutable('today', new DateTimeZone(Config::get('APP_TIMEZONE', 'Asia/Kolkata')));
    }

    private function day(Request $request): DateTimeImmutable
    {
        $v = new Validator();
        $date = $v->date($request->query('date') ?? $this->today()->format('Y-m-d'), 'date');
        $v->check();
        return new DateTimeImmutable($date);
    }

    private function search(Request $request, ?string $from, ?string $to): array
    {
        $v = new Validator();
        $where = [];
        $params = [];
        if ($from !== null) {
            $where[] = 'event_date BETWEEN ? AND ?';
            array_push($params, $from, $to);
        }
        $periodCount = $from === null ? null : $this->events->list($where, $params, 'newest', 1, 1)['pagination']['total'];

        // Optional extra date filters (they narrow the period, never widen it).
        foreach (['date_from' => 'event_date >= ?', 'date_to' => 'event_date <= ?'] as $key => $sql) {
            if (($value = $request->query($key)) !== null) {
                $where[] = $sql;
                $params[] = $v->date($value, $key);
            }
        }
        if ($from === null && ($value = $request->query('date')) !== null) {
            $where[] = 'event_date = ?';
            $params[] = $v->date($value, 'date');
        }

        $like = static fn (string $s): string => '%' . addcslashes($s, '\\%_') . '%';
        $digits = static fn (string $s): string => preg_replace('/[\s()-]+/', '', $s);
        if (($s = $request->query('search')) !== null) {
            $phone = $digits($s);
            $where[] = '(customer_name LIKE ? OR customer_phone LIKE ?)';
            array_push($params, $like($s), $like($phone === '' ? $s : $phone));
        }
        if (($s = $request->query('name')) !== null) {
            $where[] = 'customer_name LIKE ?';
            $params[] = $like($s);
        }
        if (($s = $request->query('phone')) !== null) {
            $where[] = 'customer_phone LIKE ?';
            $params[] = $like($digits($s));
        }

        $sort = $request->query('sort') ?? 'newest';
        if (!in_array($sort, ['newest', 'oldest'], true)) {
            $v->fail('sort', 'Use newest or oldest.');
        }
        $page = $v->int($request->query('page') ?? '1', 'page', 1, 100000);
        $perPage = $v->int($request->query('per_page') ?? '20', 'per_page', 1, 100);
        $v->check();

        $result = $this->events->list($where, $params, $sort, $page, $perPage);
        if ($from !== null) {
            $result = ['period' => ['from' => $from, 'to' => $to, 'event_count' => $periodCount]] + $result;
        }
        return $result;
    }
}
