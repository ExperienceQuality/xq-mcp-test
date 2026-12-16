#!/usr/bin/env bash
set -euxo pipefail
WORKDIR="${1:?workdir}"
mkdir -p "$WORKDIR"
cd "$WORKDIR"

openssl version
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 1 \
  -subj "/CN=xq-spike-ca"
cat > server.ext <<'EXT'
subjectAltName=DNS:localhost,IP:127.0.0.1
EXT
openssl req -newkey rsa:2048 -nodes -keyout server.key -out server.csr \
  -subj "/CN=localhost"
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -out server.crt -days 1 -extfile server.ext

if command -v keytool >/dev/null 2>&1; then
  keytool -importcert -noprompt -alias spike-ca -file ca.crt \
    -keystore truststore.p12 -storetype PKCS12 -storepass changeit
else
  openssl pkcs12 -export -nokeys -in ca.crt -out truststore.p12 \
    -password pass:changeit -name spike-ca
fi

export WORKDIR
nohup python3 - <<'PY' >https-server.log 2>&1 &
import http.server, ssl, os
workdir = os.environ["WORKDIR"]
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.end_headers()
        self.wfile.write(b"spike-ok")
    def log_message(self, *args):
        pass
httpd = http.server.HTTPServer(("127.0.0.1", 8443), Handler)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(os.path.join(workdir, "server.crt"), os.path.join(workdir, "server.key"))
httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
httpd.serve_forever()
PY
echo $! > https-server.pid
for i in $(seq 1 30); do
  if curl -sk --cacert ca.crt https://localhost:8443/ | grep -q spike-ok; then
    break
  fi
  sleep 0.5
done
curl -sk --cacert ca.crt https://localhost:8443/ | grep spike-ok
echo "TRUSTSTORE_PATH=$WORKDIR/truststore.p12"
echo "HTTPS_URL=https://localhost:8443/"
