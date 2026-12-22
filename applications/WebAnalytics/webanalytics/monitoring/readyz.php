<?php
require '/app/bootstrap.php';
try { redisStore()->ping(); db()->query('SELECT 1 FROM sessions LIMIT 1'); jsonOut(['status'=>'UP']); } catch(Throwable $e) { jsonOut(['status'=>'DOWN'],503); }
