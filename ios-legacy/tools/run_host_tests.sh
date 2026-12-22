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
