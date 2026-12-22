<?php
require '/app/vendor/autoload.php'; require '/app/bootstrap.php';
header('Cache-Control: no-store');
$path=parse_url($_SERVER['REQUEST_URI'],PHP_URL_PATH);
try {
$d=db();
if(str_starts_with($path,'/api/analytics')) {
 if(!admin()){header('WWW-Authenticate: Basic realm="Analytics"');jsonOut(['error'=>'Unauthorized'],401);}
 $hours=max(1,min(720,(int)($_GET['hours']??24))); $where="seen >= now() - interval '$hours hours'";
 $out=['summary'=>$d->query("SELECT count(*) sessions, count(*) FILTER (WHERE seen > now()-interval '5 minutes') active, coalesce(sum(requests),0) requests FROM sessions WHERE $where")->fetch(PDO::FETCH_ASSOC)];
 foreach(['country','browser','os','device','ip_version','pod'] as $field) $out[$field]=$d->query("SELECT $field label,count(*) value FROM sessions WHERE $where GROUP BY $field ORDER BY value DESC LIMIT 30")->fetchAll(PDO::FETCH_ASSOC);
 $out['timeline']=$d->query("SELECT date_trunc('hour',started) label,count(*) value FROM sessions WHERE started >= now()-interval '$hours hours' GROUP BY 1 ORDER BY 1")->fetchAll(PDO::FETCH_ASSOC);
 jsonOut($out);
}
$r=redisStore(); $ip=$_SERVER['REMOTE_ADDR']??''; $id=$_COOKIE['wsa']??'';
if(!preg_match('/^[a-f0-9]{64}$/D',$id)||!$r->exists('session:'.$id)) $id=bin2hex(random_bytes(32));
$r->setex('session:'.$id,1800,'1'); setcookie('wsa',$id,['expires'=>0,'path'=>'/','secure'=>getenv('COOKIE_SECURE')!=='false','httponly'=>true,'samesite'=>'Lax']);
$geo=['country'=>'Unknown','city'=>'Unknown','asn'=>'Unknown'];
foreach(['City','ASN'] as $kind){try{$reader=new GeoIp2\Database\Reader('/geoip/GeoLite2-'.$kind.'.mmdb');if($kind==='City'){$g=$reader->city($ip);$geo['country']=$g->country->isoCode??'Unknown';$geo['city']=$g->city->name??'Unknown';}else{$g=$reader->asn($ip);$geo['asn']=$g->autonomousSystemOrganization??'Unknown';}}catch(Throwable $e){}}
$dd=new DeviceDetector\DeviceDetector($_SERVER['HTTP_USER_AGENT']??'');$dd->parse();$client=$dd->getClient();$os=$dd->getOs();
$info=['ip'=>$ip]+$geo+['browser'=>$client['name']??'Unknown','os'=>$os['name']??'Unknown','device'=>$dd->isBot()?'bot':($dd->getDeviceName()?:'Unknown'),'ip_version'=>filter_var($ip,FILTER_VALIDATE_IP,FILTER_FLAG_IPV6)?'IPv6':'IPv4','pod'=>getenv('POD_NAME')?:gethostname(),'namespace'=>getenv('POD_NAMESPACE')?:'local','node'=>getenv('NODE_NAME')?:'Unknown','protocol'=>$_SERVER['SERVER_PROTOCOL']??'Unknown','language'=>$_SERVER['HTTP_ACCEPT_LANGUAGE']??'Unknown','server_timezone'=>date_default_timezone_get()];
$key=hash('sha256',$id);
if($path==='/api/client' && $_SERVER['REQUEST_METHOD']==='POST') { $body=json_decode(file_get_contents('php://input',false,null,0,4096),true); $safe=[]; foreach(['timezone','screen','language','load_ms','ttfb_ms'] as $k) if(isset($body[$k])&&is_scalar($body[$k])) $safe[$k]=substr((string)$body[$k],0,100); $s=$d->prepare('UPDATE sessions SET client=CAST(? AS jsonb) WHERE id=?');$s->execute([json_encode($safe),$key]);jsonOut(['ok'=>true]); }
if($path!=='/' && $path!=='/api/session') jsonOut(['error'=>'Not found'],404);
$s=$d->prepare('INSERT INTO sessions(id,country,browser,os,device,ip_version,pod) VALUES(?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET seen=now(),requests=sessions.requests+1,pod=excluded.pod RETURNING started,seen,requests');$s->execute([$key,$info['country'],$info['browser'],$info['os'],$info['device'],$info['ip_version'],$info['pod']]);$info+=$s->fetch(PDO::FETCH_ASSOC);
if($path==='/api/session') jsonOut($info);
} catch(Throwable $e){error_log('Application dependency failure: '.get_class($e));jsonOut(['error'=>'Service unavailable'],503);}
?>
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Web Session Analytics</title><style>body{font:16px system-ui;background:#101827;color:#e5edf8;margin:2rem}section{background:#1e293b;padding:1.2rem;border-radius:12px;margin:1rem 0}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:1rem}dt{color:#9bb2cc}dd{margin:0 0 .7rem;overflow-wrap:anywhere}button,select{padding:.6rem} .bar{background:#38bdf8;height:12px;border-radius:4px}small{color:#a5b4fc}</style><h1>Web Session Analytics</h1><section><h2>Current session</h2><dl><?php foreach($info as $k=>$v){echo '<dt>'.htmlspecialchars($k).'</dt><dd>'.htmlspecialchars((string)$v).'</dd>';} ?></dl><div id="client"></div></section><section><h2>Session analytics</h2><select id="hours"><option value="1">Last hour</option><option value="24" selected>Last 24 hours</option><option value="168">Last 7 days</option><option value="720">Last 30 days</option></select> <button id="refresh">Load / refresh analytics</button><p id="summary"></p><main id="charts"></main></section><script>
const client={timezone:Intl.DateTimeFormat().resolvedOptions().timeZone,screen:screen.width+' × '+screen.height,language:navigator.language};document.getElementById('client').textContent=JSON.stringify(client);window.addEventListener('load',()=>{const p=performance.getEntriesByType('navigation')[0];if(p){client.load_ms=p.duration;client.ttfb_ms=p.responseStart;}fetch('/api/client',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(client)}).catch(()=>{});});
async function refresh(){const r=await fetch('/api/analytics?hours='+document.getElementById('hours').value);if(!r.ok){document.getElementById('summary').textContent='Analytics requires administrator access';return;}const d=await r.json();document.getElementById('summary').textContent=Object.entries(d.summary).map(([k,v])=>k+': '+v).join(' | ');const root=document.getElementById('charts');root.replaceChildren();for(const [k,rows] of Object.entries(d)){if(k==='summary')continue;const s=document.createElement('section'),h=document.createElement('h3');h.textContent=k;s.append(h);const max=Math.max(1,...rows.map(x=>Number(x.value)));for(const row of rows){const t=document.createElement('div');t.textContent=row.label+' — '+row.value;const b=document.createElement('div');b.className='bar';b.style.width=(100*row.value/max)+'%';s.append(t,b);}root.append(s);}}document.getElementById('refresh').onclick=refresh;
</script></html>
