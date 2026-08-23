#!/bin/bash
set -euo pipefail

identity="${WEAWM_CODESIGN_IDENTITY:-WeaWM Local Code Signing}"
keychain="${WEAWM_KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"

if security find-identity -v -p codesigning "$keychain" | grep -Fq "\"$identity\""; then
    echo "Code-signing identity already exists: $identity"
    exit 0
fi

temp_dir="$(mktemp -d)"
trap '/bin/rm -rf "$temp_dir"' EXIT
password="$(openssl rand -hex 24)"

cat >"$temp_dir/extensions.cnf" <<EOF
[req]
distinguished_name = subject
x509_extensions = extensions
prompt = no

[subject]
CN = $identity

[extensions]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF

openssl req -new -newkey rsa:3072 -nodes -x509 -sha256 -days 3650 \
    -config "$temp_dir/extensions.cnf" \
    -keyout "$temp_dir/key.pem" -out "$temp_dir/certificate.pem"
openssl pkcs12 -export -legacy -name "$identity" \
    -inkey "$temp_dir/key.pem" -in "$temp_dir/certificate.pem" \
    -passout "pass:$password" -out "$temp_dir/identity.p12"
security import "$temp_dir/identity.p12" -k "$keychain" -P "$password" \
    -T /usr/bin/codesign -T /usr/bin/security
security add-trusted-cert -r trustRoot -p codeSign -k "$keychain" \
    "$temp_dir/certificate.pem"

if ! security find-identity -v -p codesigning "$keychain" | grep -Fq "\"$identity\""; then
    echo "Certificate was imported but is not a usable code-signing identity." >&2
    echo "Open Keychain Access, inspect '$identity', and ensure Code Signing is trusted." >&2
    exit 1
fi

echo "Created local code-signing identity: $identity"
