#!/usr/bin/env bash
# Converte o keystore público PKCS#12 (signing/release.p12) para JKS
# (formato lido pelo signingConfig do Gradle). Requer keytool (JDK 17+).
set -euo pipefail
cd "$(dirname "$0")/.."

SENHA="pato1934"
ORIGEM="signing/release.p12"
DESTINO="android/app/release.jks"

if [ ! -f "$ORIGEM" ]; then
  echo "✗ $ORIGEM não encontrado — rode: python3 scripts/make_keystore.py" >&2
  exit 1
fi

rm -f "$DESTINO"
keytool -importkeystore \
  -srckeystore "$ORIGEM" -srcstoretype PKCS12 -srcstorepass "$SENHA" \
  -destkeystore "$DESTINO" -deststorepass "$SENHA" -destkeypass "$SENHA" \
  -noprompt

echo "✓ keystore JKS pronto em $DESTINO"
