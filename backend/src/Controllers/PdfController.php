<?php
declare(strict_types=1);

namespace VS\Controllers;

use VS\Http\Request;
use VS\Http\Response;
use VS\Services\PdfService;

final class PdfController
{
    public function __construct(private PdfService $pdfs) {}

    public function upload(Request $r): void { Response::json($this->pdfs->upload($r, $r->params['id']), 201); }
    public function index(Request $r): void { Response::json($this->pdfs->versions($r->params['id'])); }
    public function view(Request $r): void { $this->pdfs->stream($r, $r->params['id'], $r->params['version'], false); }
    public function download(Request $r): void { $this->pdfs->stream($r, $r->params['id'], $r->params['version'], true); }
    public function verify(Request $r): void { Response::json($this->pdfs->verify($r, $r->params['id'], $r->params['version'])); }
}
