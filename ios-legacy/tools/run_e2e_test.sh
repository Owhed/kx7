#!/bin/bash
# End-to-end network test on Linux: the app's KXNetwork + MtProtoKit (GNUstep, libdispatch) talk to
# Tests/e2e/fake_mtproto.py on localhost: obfuscated transport, auth key exchange, MTProto 2.0,
# auth.sendCode with a PHONE_MIGRATE_4 on the way. The real servers can't be reached from the cloud container.
# Copies of three files are patched for the host: the server key (a throwaway key made here), the
# address (127.0.0.1), and GCDAsyncSocket without SecureTransport.
set -e
cd "$(dirname "$0")/.."
OUT=${OUT:-/tmp/kx7-e2e}
HOSTCC=${HOSTCC:-hostcc}
rm -rf "${OUT:?}/src" "${OUT:?}/obj"
mkdir -p "$OUT/src" "$OUT/obj"
python3 -I - "$OUT" <<'PY'
import sys, re, os
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives import serialization
out = sys.argv[1]
k = rsa.generate_private_key(public_exponent=65537, key_size=2048)
open(out + '/key.pem', 'wb').write(k.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.TraditionalOpenSSL, serialization.NoEncryption()))
pub = k.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.PKCS1).decode().strip().split('\n')
s = open('MtProtoKit/Sources/MTDatacenterAuthMessageService.m').read()
i = s.index('productionPublicKeys = @[')
a = s.index('initWithPublicKey:', i) + len('initWithPublicKey:'); b = s.index('-----END RSA PUBLIC KEY-----"', a) + len('-----END RSA PUBLIC KEY-----"')
open(out + '/src/MTDatacenterAuthMessageService.m', 'w').write(s[:a] + '@"' + '\\n"\n"'.join(pub) + '"' + s[b:])
s = open('Sources/Core/KXNetwork.m').read()
s = re.sub(r'@\[@"149[^\]]*\]', '@[@"127.0.0.1"]', s)
s = s.replace('initWithIp:ip port:443', 'initWithIp:ip port:(uint16_t)atoi(getenv("KX_TEST_PORT") ?: "443")')
open(out + '/src/KXNetwork.m', 'w').write(s)
s = open('MtProtoKit/Sources/MTApiEnvironment.m').read()
s = s.replace('_systemVersion = [[[pInfo operatingSystemVersionString] componentsSeparatedByString:@" "] objectAtIndex:1];', '_systemVersion = @"6.1.6"; (void)pInfo;')
open(out + '/src/MTApiEnvironment.m', 'w').write(s)
h = open('MtProtoKit/Sources/GCDAsyncSocket.h').read()
i = h.index('#if TARGET_OS_IPHONE'); j = h.index('\n#endif', h.index('#else', h.index('SECURE_TRANSPORT_MAYBE_UNAVAILABLE 1\n\n  #endif')))
open(out + '/src/GCDAsyncSocket.h', 'w').write(h[:i] + '#define IS_SECURE_TRANSPORT_AVAILABLE NO\n#define SECURE_TRANSPORT_MAYBE_AVAILABLE 0\n#define SECURE_TRANSPORT_MAYBE_UNAVAILABLE 1\n' + h[j + len('\n#endif'):])
m = open('MtProtoKit/Sources/GCDAsyncSocket.m').read()
m = re.sub(r'(#if SECURE_TRANSPORT_MAYBE_AVAILABLE\s*\n\s*estimatedBytesAvailable = socketFDBytesAvailable;)', r'estimatedBytesAvailable = socketFDBytesAvailable; hasBytesAvailable = (estimatedBytesAvailable > 0);\n\1', m, count=1)
m = m.replace('\treturn sslContext;\n}\n\n#endif', '\treturn NULL;\n}\n\n#endif')
open(out + '/src/GCDAsyncSocket.m', 'w').write(m)
PY
FLAGS="-DFOUNDATION_EXTERN=extern -ITests/e2e/include -include Tests/e2e/include/e2e_compat.h -include Tests/host_compat.h -I/opt/gs/include \
  -IMtProtoKit/PublicHeaders -IMtProtoKit/Sources -IMtProtoKit/Sources/Utils -IMtProtoKit/Crypto -IThirdParty/libtommath -ITests/host_include -ISources/TL -ISources/Core \
  -include MtProtoKit/Sources/KXLegacyCompat.h -include Security/Security.h -fobjc-arc -fblocks -w \
  -Wno-error=implicit-function-declaration -Wno-error=int-conversion -Wno-error=incompatible-function-pointer-types"
FILES=""
for f in MtProtoKit/Sources/*.m MtProtoKit/Sources/Utils/*.m; do
  case "$(basename "$f")" in
    MTHttpRequestOperation.m|MTConnectionProbing.m|PingFoundation.m|GCDAsyncSocket.m|MTDatacenterAuthMessageService.m|MTApiEnvironment.m) ;;
    *) FILES="$FILES $f" ;;
  esac
done
FILES="$FILES $OUT/src/*.m Sources/Core/KXKeychain.m Sources/Core/KXSerialization.m Sources/TL/KXTL.m MtProtoKit/Crypto/KXTomEncryptionProvider.m Tests/host_compat.m Tests/e2e/e2e_main.m Tests/e2e/stubs.m"
pids=()
for f in $FILES; do
  $HOSTCC $FLAGS -c "$f" -o "$OUT/obj/$(echo "$f" | tr '/' '_').o" & pids+=($!)
  if [ ${#pids[@]} -ge 8 ]; then wait "${pids[0]}"; pids=("${pids[@]:1}"); fi
done
for p in "${pids[@]}"; do wait "$p"; done
for f in ThirdParty/libtommath/*.c; do cc -c -O2 -IThirdParty/libtommath "$f" -o "$OUT/obj/$(basename "$f").o"; done
$HOSTCC "$OUT"/obj/*.o -L/opt/gs/lib -ldispatch -lcrypto -lz -lm -o "$OUT/kx7-e2e-client"
PORT=$((20000 + RANDOM % 20000))
# a fresh keychain and defaults (the main datacenter) each run; GNUstep keeps them under the real home
rm -f ~/GNUstep/Defaults/kx7-e2e-client.plist ~/GNUstep/Library/kx7/mtproto.plist
MIGRATE=1 timeout 70 python3 -I Tests/e2e/fake_mtproto.py "$PORT" "$OUT/key.pem" > "$OUT/server.log" 2>&1 &
SERVER=$!
sleep 1
set +e
KX_TL_SCHEME="$PWD/Resources/scheme.tl" KX_TEST_PORT=$PORT timeout 60 "$OUT/kx7-e2e-client" > "$OUT/client.log" 2>&1
STATUS=$?
kill $SERVER 2>/dev/null
grep -E "^completion|^HANG" "$OUT/client.log" || tail -5 "$OUT/client.log"
grep -E "PHONE_|auth key ready" "$OUT/server.log"
if [ $STATUS -eq 0 ] && grep -q "error PHONE_NUMBER_INVALID" "$OUT/client.log" && grep -q "PHONE_MIGRATE_4 on dc 2" "$OUT/server.log"; then
  echo "E2E test: ok"
else
  echo "E2E test: FAIL"; exit 1
fi
