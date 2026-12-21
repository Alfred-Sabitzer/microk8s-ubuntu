<?php
function db(): PDO { static $db; return $db ??= new PDO('pgsql:host='.(getenv('POSTGRES_HOST')?:'postgres').';port='.(getenv('POSTGRES_PORT')?:5432).';dbname='.(getenv('POSTGRES_DATABASE')?:'analytics').';sslmode='.(getenv('POSTGRES_SSLMODE')?:'prefer').';connect_timeout=2',getenv('POSTGRES_USER')?:'analytics',getenv('POSTGRES_PASSWORD')?:'', [PDO::ATTR_ERRMODE=>PDO::ERRMODE_EXCEPTION]); }
function redisStore(): Redis { $r=new Redis(); $r->connect(getenv('REDIS_HOST')?:'redis',(int)(getenv('REDIS_PORT')?:6379),1); if(getenv('REDIS_PASSWORD')) $r->auth(getenv('REDIS_PASSWORD')); return $r; }
function admin(): bool { $secret=getenv('ANALYTICS_PASSWORD'); return $secret && hash_equals($secret,$_SERVER['PHP_AUTH_PW']??'') && ($_SERVER['PHP_AUTH_USER']??'')==='admin'; }
function jsonOut($data,int $code=200): never { http_response_code($code); header('Content-Type: application/json'); echo json_encode($data,JSON_INVALID_UTF8_SUBSTITUTE|JSON_HEX_TAG|JSON_HEX_AMP); exit; }
