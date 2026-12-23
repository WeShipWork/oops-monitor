#!/bin/bash
# Checks which HTTPS servers the client trusts. It changes the system certificate
# list, so it runs only inside a container:
#
#   docker run --rm -v "$PWD:/repo:ro" node:26-bookworm bash /repo/tests/certificates.sh /repo/dist/oops-monitor
#
# Pass --public as the second argument to test a public health address too.
set -eu
[ -e /.dockerenv ] || { echo "Run this script inside a container." >&2; exit 2; }
client=$(realpath "${1:?usage: certificates.sh <path to oops-monitor> [--public]}")
public=${2:-}
work=$(mktemp -d)
cd "$work"
bundle=/etc/ssl/certs/ca-certificates.crt
cp "$bundle" system.crt

key() { openssl ecparam -name prime256v1 -genkey -noout -out "$1.key"; openssl req -new -key "$1.key" -subj "/CN=$2" -out "$1.csr"; }
sign() { openssl x509 -req -in "$1.csr" -CA "$2.pem" -CAkey "$2.key" -CAcreateserial -days 5 -extfile "$3" -out "$1.pem" 2>/dev/null; }
openssl ecparam -name prime256v1 -genkey -noout -out root.key
openssl req -x509 -new -key root.key -subj "/CN=Test Root" -days 5 -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" -out root.pem
key middle "Test Intermediate"; key good localhost; key leaf other.test; key forged localhost
printf 'basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\n' > ca.ext
printf 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:localhost\n' > local.ext
printf 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:other.test\n' > other.ext
sign middle root ca.ext; sign good middle local.ext; sign leaf root other.ext
# The owner of other.test signs a certificate for localhost. A client must refuse it.
sign forged leaf local.ext
cat good.pem middle.pem > good-chain.pem
cat forged.pem leaf.pem > forged-chain.pem

cat > server.mjs <<'J'
import fs from "node:fs";
import http from "node:http";
import https from "node:https";
const answer = (req, res) => { req.resume(); req.on("end", () => res.end("ok")); };
for (const [port, name] of [[18443, "good"], [18444, "forged"]])
  https.createServer({ key: fs.readFileSync(`${name}.key`), cert: fs.readFileSync(`${name}-chain.pem`) }, answer).listen(port);
http.createServer(answer).listen(18500, () => console.log("ready"));
J
node server.mjs > server.log & server=$!
trap 'kill $server; cp "$work/system.crt" "$bundle"' EXIT
until grep -q ready server.log; do sleep 0.1; done

failed=0
expect() {
  want=$1 name=$2; shift 2
  got=0; timeout 9 "$@" >/dev/null 2>error.log || got=$?
  if [ "$got" = "$want" ]; then echo "PASS  $name"; else failed=1; echo "FAIL  $name: exit $got, expected $want. $(head -c 200 error.log)"; fi
}
good="ping --url https://localhost:18443/ping/test"
forged="ping --url https://localhost:18444/ping/test"
site="until --url http://127.0.0.1:18500/ping/test --check-http https://oops.weship.work/healthz --deadline 4000"
online() { [ "$public" != --public ] || expect "$@"; }

online 0 "public site" "$client" $site
expect 1 "private CA that is not installed" "$client" $good
cat root.pem >> "$bundle"
expect 0 "private CA that is installed" "$client" $good
expect 1 "forged certificate" "$client" $forged
cp system.crt "$bundle"
expect 1 "broken SSL_CERT_FILE setting" env SSL_CERT_FILE=/nothing SSL_CERT_DIR=/nothing "$client" $good

jail=$work/empty
mkdir -p "$jail/etc" "$jail/dev"
cp /etc/resolv.conf /etc/hosts "$jail/etc/"
mknod -m 666 "$jail/dev/urandom" c 1 9
mknod -m 666 "$jail/dev/null" c 1 3
cp "$client" "$jail/client"; cp root.pem "$jail/root.pem"
online 0 "empty container, public site" chroot "$jail" /client $site
expect 1 "empty container, private CA" chroot "$jail" /client $good
expect 1 "empty container, forged certificate" chroot "$jail" /client $forged
expect 0 "empty container, private CA in SSL_CERT_FILE" env SSL_CERT_FILE=/root.pem chroot "$jail" /client $good
mkdir -p "$jail/etc/pki/ca-trust/extracted/pem"
cp root.pem "$jail/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem"
expect 0 "Red Hat path, private CA" chroot "$jail" /client $good
online 1 "Red Hat path, public site that is not in the list" chroot "$jail" /client $site
rm -r "$jail/etc/pki"; mkdir -p "$jail/etc/ssl"; : > "$jail/etc/ssl/cert.pem"
online 1 "empty certificate file" chroot "$jail" /client $site
exit $failed
