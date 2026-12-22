# kx7 for iOS 6 (iPhone 3GS, iPod touch 4G): pure Objective-C, armv7, built with Theos.
# The SDK only gives the headers and stubs to link against; -Wunguarded-availability turns every API newer than
# the deployment target (iOS 6.0) into an error, so a newer SDK (theos/sdks iPhoneOS10.3.sdk) is safe to use.
# KX_SDK=6.1 builds against iPhoneOS6.1.sdk when it is in $THEOS/sdks.
KX_SDK ?= 10.3
TARGET := iphone:clang:$(KX_SDK):6.0
ARCHS = armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = kx7
kx7_FILES = $(shell find Sources MtProtoKit/Sources MtProtoKit/Crypto -name '*.m') $(wildcard ThirdParty/libtommath/*.c) $(shell find ThirdParty/libwebp ThirdParty/opus ThirdParty/ogg ThirdParty/opusfile -name '*.c')
kx7_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore Security SystemConfiguration CFNetwork MobileCoreServices ImageIO AudioToolbox MediaPlayer AVFoundation CoreMedia
kx7_LIBRARIES = z sqlite3 gcc_s.1
# The theos/sdks stubs of libobjc have no struct-return message sends for armv7, though iOS 6's libobjc has them:
# leave them for dyld to find at launch.
kx7_LDFLAGS = -Wl,-U,_objc_msgSend_stret -Wl,-U,_objc_msgSendSuper_stret -Wl,-U,_objc_msgSendSuper2_stret
# Theos adds -fmodules otherwise, and its vendor headers then shadow SDK frameworks
kx7_USE_MODULES = 0
kx7_CFLAGS = -fobjc-arc -Wall -Werror -Wunguarded-availability -Werror=unguarded-availability -Wno-deprecated-declarations -fno-modules \
	-include MtProtoKit/Sources/KXLegacyCompat.h -IMtProtoKit/PublicHeaders -IMtProtoKit/Sources -IMtProtoKit/Crypto -IThirdParty/libtommath -IThirdParty/libwebp \
	-IThirdParty/opus/include -IThirdParty/opus/include/opus -IThirdParty/opus/celt -IThirdParty/opus/silk -IThirdParty/opus/silk/fixed -IThirdParty/opus/src -IThirdParty/ogg/include -IThirdParty/opusfile/include \
	-DOPUS_BUILD -DFIXED_POINT -DDISABLE_FLOAT_API -DUSE_ALLOCA -DHAVE_LRINT -DHAVE_LRINTF -DOP_FIXED_POINT -DOP_DISABLE_FLOAT_API -DOP_DISABLE_HTTP \
	$(addprefix -I,$(shell find Sources -type d))

include $(THEOS_MAKE_PATH)/application.mk
