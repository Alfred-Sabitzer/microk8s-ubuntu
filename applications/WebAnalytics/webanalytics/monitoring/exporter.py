import json, os, re, socketserver, subprocess, urllib.request
from prometheus_client import Counter, Histogram, REGISTRY, start_http_server
from prometheus_client.core import GaugeMetricFamily, CounterMetricFamily
requests=Counter('web_http_requests_total','Application requests',['method','status'])
duration=Histogram('web_http_request_duration_seconds','Request latency',['status_class'])
size=Histogram('web_http_response_size_bytes','Response bytes',buckets=(128,1024,4096,65536,1048576))
reqsize=Histogram('web_http_request_size_bytes','Request bytes',buckets=(128,1024,4096,65536,1048576))
upstream=Histogram('web_http_upstream_duration_seconds','Upstream latency')
errors=Counter('web_exporter_errors_total','Exporter errors',['source'])
class Handler(socketserver.BaseRequestHandler):
 def handle(self):
  try:
   raw=self.request[0].decode(); d=json.loads(raw[raw.index('{'):]); m=d['method']; s=str(int(d['status'])); requests.labels(m if m in ('GET','POST','PUT','DELETE','PATCH','HEAD','OPTIONS') else 'OTHER',s).inc(); duration.labels(s[0]+'xx').observe(float(d['duration'])); size.observe(float(d['size'])); reqsize.observe(float(d['request_size']))
   for v in re.findall(r'\d+(?:\.\d+)?',d['upstream']): upstream.observe(float(v))
  except Exception: errors.labels('log').inc()
class Collector:
 def collect(self):
  try:
   text=urllib.request.urlopen('http://127.0.0.1:8081/nginx_status',timeout=2).read().decode(); a,b,c,d,e,f,g=map(int,re.search(r'Active connections:\s+(\d+).*?server accepts handled requests\s+(\d+)\s+(\d+)\s+(\d+).*?Reading:\s+(\d+)\s+Writing:\s+(\d+)\s+Waiting:\s+(\d+)',text,re.S).groups())
   yield GaugeMetricFamily('nginx_up','NGINX available',value=1)
   for k,v in zip(('active','reading','writing','waiting'),(a,e,f,g)): yield GaugeMetricFamily('nginx_connections_'+k,k,value=v)
   for k,v in zip(('connections_accepted','connections_handled','http_requests'),(b,c,d)): yield CounterMetricFamily('nginx_'+k,k,value=v)
  except Exception: yield GaugeMetricFamily('nginx_up','NGINX available',value=0)
  try:
   env=dict(os.environ,SCRIPT_NAME='/fpm-status',SCRIPT_FILENAME='/fpm-status',REQUEST_METHOD='GET',QUERY_STRING='json',REQUEST_URI='/fpm-status?json',SERVER_PROTOCOL='HTTP/1.1'); raw=subprocess.check_output(['cgi-fcgi','-bind','-connect','127.0.0.1:9001'],env=env,timeout=3).decode(); data=json.loads(raw[raw.index('{'):]); yield GaugeMetricFamily('phpfpm_up','FPM available',value=1)
   for k in ('active processes','idle processes','total processes','listen queue','max listen queue','listen queue len','max active processes'): yield GaugeMetricFamily('phpfpm_'+k.replace(' ','_'),k,value=data[k])
   for k,n in [('accepted conn','accepted_connections'),('max children reached','max_children_reached'),('slow requests','slow_requests')]: yield CounterMetricFamily('phpfpm_'+n,k,value=data[k])
  except Exception: yield GaugeMetricFamily('phpfpm_up','FPM available',value=0)
if __name__=='__main__':
 REGISTRY.register(Collector()); server=socketserver.UDPServer(('127.0.0.1',9515),Handler); start_http_server(9100,addr='127.0.0.1'); server.serve_forever()
