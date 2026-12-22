#!/bin/bash
# Builds kx7 (iOS 6, armv7) without Theos, with the same flags, to check compile and link errors quickly.
# TOOLCHAIN: dir with clang (L1ghtmann iOS toolchain), SDK: iPhoneOS10.3.sdk. Output: $OUT/kx7 (checked by check_macho.py).
set -e
cd "$(dirname "$0")/.."
TOOLCHAIN=${TOOLCHAIN:-/opt/kx/toolchain/linux/iphone/bin}
SDK=${SDK:-/opt/kx/sdks/iPhoneOS10.3.sdk}
OUT=${OUT:-/tmp/kx7-local}
mkdir -p "$OUT/obj"
INCLUDES="-include MtProtoKit/Sources/KXLegacyCompat.h -IMtProtoKit/PublicHeaders -IMtProtoKit/Sources -IMtProtoKit/Crypto -IThirdParty/libtommath -IThirdParty/libwebp -IThirdParty/opus/include -IThirdParty/opus/include/opus -IThirdParty/opus/celt -IThirdParty/opus/silk -IThirdParty/opus/silk/fixed -IThirdParty/opus/src -IThirdParty/ogg/include -IThirdParty/opusfile/include -DOPUS_BUILD -DFIXED_POINT -DDISABLE_FLOAT_API -DUSE_ALLOCA -DHAVE_LRINT -DHAVE_LRINTF -DOP_FIXED_POINT -DOP_DISABLE_FLOAT_API -DOP_DISABLE_HTTP $(find Sources -type d | sed 's/^/-I/')"
COMMON="-target armv7-apple-ios6.0 -isysroot $SDK -Os -fno-modules"
WARN="-Wall -Werror -Wunguarded-availability -Werror=unguarded-availability -Wno-deprecated-declarations"
FILES="$(find Sources MtProtoKit/Sources MtProtoKit/Crypto -name '*.m') $(ls ThirdParty/libtommath/*.c) $(find ThirdParty/libwebp ThirdParty/opus ThirdParty/ogg ThirdParty/opusfile -name '*.c')"
pids=(); objs=()
for f in $FILES; do
  o="$OUT/obj/$(echo "$f" | tr '/' '_').o"
  objs+=("$o")
  if [ "$f" -nt "$o" ] || [ ! -f "$o" ] || [ -n "$FORCE" ]; then
    case "$f" in
      *.m) "$TOOLCHAIN/clang" -c $COMMON -fobjc-arc $WARN $INCLUDES "$f" -o "$o" & ;;
      *.c) "$TOOLCHAIN/clang" -c $COMMON $WARN $INCLUDES "$f" -o "$o" & ;;
    esac
    pids+=($!)
    if [ ${#pids[@]} -ge 8 ]; then wait "${pids[0]}" || exit 1; pids=("${pids[@]:1}"); fi
  fi
done
for p in "${pids[@]}"; do wait "$p" || exit 1; done
"$TOOLCHAIN/clang" $COMMON "${objs[@]}" -o "$OUT/kx7" \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework Security \
  -framework SystemConfiguration -framework CFNetwork -framework MobileCoreServices -framework ImageIO -framework AudioToolbox -framework MediaPlayer -framework AVFoundation -framework CoreMedia \
  -lz -lsqlite3 -lgcc_s.1 -Wl,-U,_objc_msgSend_stret -Wl,-U,_objc_msgSendSuper_stret -Wl,-U,_objc_msgSendSuper2_stret 2>&1 | grep -v "built for iOS Simulator\|is deprecated" || true
python3 -I tools/check_macho.py "$OUT/kx7"
