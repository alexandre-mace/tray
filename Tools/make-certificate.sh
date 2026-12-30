#!/bin/zsh
# Crée le certificat de signature « Tray local » dans le trousseau de session. La clé reste sur ce Mac et
# ne peut pas en être exportée ; macOS demande l'accord de l'utilisateur quand codesign s'en sert.
set -e
if security find-certificate -c "Tray local" >/dev/null 2>&1; then
  echo "Le certificat « Tray local » existe déjà"
  exit 0
fi
umask 077
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
export P12_PASSWORD="$(/usr/bin/openssl rand -hex 24)"
/usr/bin/openssl req -x509 -newkey rsa:3072 -nodes -sha256 -days 3650 -config /dev/stdin \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>"$WORK/log" <<'CONF' || { cat "$WORK/log" >&2; exit 1 }
[req]
distinguished_name = name
x509_extensions = usage
prompt = no
[name]
CN = Tray local
[usage]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "Tray local" \
  -out "$WORK/tray.p12" -passout env:P12_PASSWORD
security import "$WORK/tray.p12" -x -P "$P12_PASSWORD" >/dev/null
echo "Certificat « Tray local » ajouté au trousseau de session"
