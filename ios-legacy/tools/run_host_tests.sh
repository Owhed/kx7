#!/bin/bash
# Runs ios-legacy's host tests (TL, crypto, storage) on Linux with GNUstep + libobjc2 (ARC), or on macOS.
# HOSTCC: a compiler wrapper that adds the Foundation flags (default: clang with gnustep-config).
set -e
cd "$(dirname "$0")/.."
OUT=${TMPDIR:-/tmp}/kx7-host-tests
mkdir -p "$OUT"
HOSTCC=${HOSTCC:-hostcc}
HOSTFLAGS="-DFOUNDATION_EXTERN=extern -include Tests/host_compat.h -I/opt/gs/include"
MTP="-IMtProtoKit/PublicHeaders -IMtProtoKit/Sources -IThirdParty/libtommath"
export KX_TL_SCHEME="$PWD/Resources/scheme.tl"
$HOSTCC $HOSTFLAGS $MTP -ISources/TL Tests/TLTests.m Sources/TL/KXTL.m MtProtoKit/Sources/MTGzip.m MtProtoKit/Sources/MTLogging.m -o "$OUT/tl" && "$OUT/tl"
# SRP and the libtommath crypto provider: CommonCrypto and SecRandom come from OpenSSL (Tests/host_include)
CRYPTO="-ITests/host_include -IMtProtoKit/Crypto -ISources/Core -lcrypto"
$HOSTCC $HOSTFLAGS $MTP -ISources/TL $CRYPTO Tests/SRPTests.m Tests/host_compat.m Sources/Core/KXSRP.m Sources/TL/KXTL.m \
  MtProtoKit/Crypto/KXTomEncryptionProvider.m MtProtoKit/Sources/MTEncryption.m MtProtoKit/Sources/MTAes.m MtProtoKit/Sources/MTBuffer.m MtProtoKit/Sources/MTBufferReader.m \
  MtProtoKit/Sources/MTGzip.m MtProtoKit/Sources/MTLogging.m ThirdParty/libtommath/*.c -o "$OUT/srp"
python3 -I tools/srp_check.py "$OUT/srp" "$OUT"
# the Lottie player (animated stickers): Core Graphics on cairo; renders every .tgs of the main app, PNGs in $OUT/lottie-frames
mkdir -p "$OUT/lottie-frames"
$HOSTCC $HOSTFLAGS -DKX_LOTTIE_HOST -ITests/host_include -IMtProtoKit/PublicHeaders -ISources/Media \
  Tests/LottieTests.m Sources/Media/KXLottie.m MtProtoKit/Sources/MTGzip.m MtProtoKit/Sources/MTLogging.m -lcairo -lm -o "$OUT/lottie"
find ../ios -name '*.tgs' -print0 | xargs -0 "$OUT/lottie" "$OUT/lottie-frames" | tail -1
# voice messages: libopus + libogg + opusfile (the same sources and defines as the app)
OPUSFLAGS="-IThirdParty/opus/include -IThirdParty/opus/include/opus -IThirdParty/opus/celt -IThirdParty/opus/silk -IThirdParty/opus/silk/fixed -IThirdParty/opus/src -IThirdParty/ogg/include -IThirdParty/opusfile/include -DOPUS_BUILD -DFIXED_POINT -DDISABLE_FLOAT_API -DUSE_ALLOCA -DHAVE_LRINT -DHAVE_LRINTF -DOP_FIXED_POINT -DOP_DISABLE_FLOAT_API -DOP_DISABLE_HTTP"
mkdir -p "$OUT/opus-obj"
for f in $(find ThirdParty/opus ThirdParty/ogg ThirdParty/opusfile -name '*.c'); do
  cc -c -O2 $OPUSFLAGS -w "$f" -o "$OUT/opus-obj/$(echo "$f" | tr '/' '_').o"
done
$HOSTCC $HOSTFLAGS $OPUSFLAGS -ISources/Media Tests/OpusTests.m Sources/Media/KXOpus.m "$OUT"/opus-obj/*.o -lm -o "$OUT/opus"
"$OUT/opus" ../ios/Telegram/WatchApp/Packages/OpusKit/Tests/OpusKitTests/Resources/voice_note.ogg ../ios/submodules/TelegramVoip/Tests/Fixtures/listener-audio.ogg
# the auth key exchange needs from the libtommath provider: key fingerprint, prime checks, g^a mod p, raw RSA
$HOSTCC $HOSTFLAGS $MTP -ISources/TL $CRYPTO Tests/HandshakeTests.m Tests/host_compat.m MtProtoKit/Crypto/KXTomEncryptionProvider.m MtProtoKit/Sources/MTEncryption.m MtProtoKit/Sources/MTAes.m \
  MtProtoKit/Sources/MTBuffer.m MtProtoKit/Sources/MTBufferReader.m MtProtoKit/Sources/MTGzip.m MtProtoKit/Sources/MTLogging.m ThirdParty/libtommath/*.c -o "$OUT/handshake"
"$OUT/handshake" | tail -1
