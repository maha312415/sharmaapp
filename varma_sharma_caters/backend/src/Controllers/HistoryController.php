<?php
declare(strict_types=1);

namespace VS\Controllers;

use VS\Http\Request;
use VS\Http\Response;
use VS\Services\HistoryService;

final class HistoryController
{
    public function __construct(private HistoryService $history) {}

    public function daily(Request $r): void { Response::json($this->history->daily($r)); }
    public function weekly(Request $r): void { Response::json($this->history->weekly($r)); }
    public function monthly(Request $r): void { Response::json($this->history->monthly($r)); }
}
