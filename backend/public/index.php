<?php
declare(strict_types=1);

// Never print PHP warnings into JSON responses; they go to the server log.
ini_set('display_errors', '0');
error_reporting(E_ALL);
date_default_timezone_set('UTC');

require dirname(__DIR__) . '/src/autoload.php';

VS\App::run();
