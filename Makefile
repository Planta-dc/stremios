# StremIOS — Theos application build for iOS 8.0 and later.
#
# The deployment target is the oldest iOS that can run the app. The compile SDK
# is only the set of headers and linker stubs used to make it. See
# docs/IOS8-PORT.md for the full build and verification steps.

SDK_VERSION ?= 12.4
DEPLOYMENT_TARGET ?= 8.0
TARGET := iphone:clang:$(SDK_VERSION):$(DEPLOYMENT_TARGET)

# armv7/armv7s cover the 32-bit iPads that can run iOS 8. The iOS 8 VLC static
# library ships all three slices. Use ARCHS=arm64 for a 64-bit-only build.
ARCHS ?= armv7 armv7s arm64

INSTALL_TARGET_PROCESSES = StremIOS

# MobileVLCKit 3.1.5 is the newest VideoLAN release whose podspec still targets
# iOS 8.0. It is a static framework: the linker copies the code it needs into
# StremIOS, so there is no runtime framework to embed in Frameworks/.
# scripts/prepare-vlckit-ios8.sh puts the verified, thinned library here.
VLCKIT_FRAMEWORK ?= $(CURDIR)/.cache/vlckit/ios8/MobileVLCKit.framework
VLCKIT_PARENT := $(patsubst %/,%,$(dir $(VLCKIT_FRAMEWORK)))

# Torrent downloads use libtransmission 2.82, built for iOS 8 for armv7,
# armv7s and arm64. scripts/fetch-torrent-libs.sh downloads the verified
# static libraries into this folder at build time. They are GPL software.
TORRENT_DIR ?= $(CURDIR)/Vendor/libtransmission

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = StremIOS

WEBP_DIR = Vendor/libwebp

# The app keeps its own WebP decoder because iOS has no WebP decoder before 14.
StremIOS_FILES = $(wildcard Sources/*.m) $(wildcard Sources/*.c) \
                 $(wildcard $(WEBP_DIR)/src/dec/*.c) \
                 $(wildcard $(WEBP_DIR)/src/utils/*.c) \
                 $(wildcard $(WEBP_DIR)/src/dsp/*.c)

StremIOS_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore AVFoundation AVKit \
                      Security CoreMedia ImageIO CoreVideo CoreText VideoToolbox \
                      AudioToolbox CFNetwork SystemConfiguration MobileCoreServices \
                      CoreFoundation MobileVLCKit

# -Wno-error lets the vendored C and old VLC headers compile. The next variable
# restores the iOS 8 availability check as a hard error for Objective-C.
StremIOS_CFLAGS = -fobjc-arc -fblocks -DHAVE_LIBWEBP=1 -DWEBP_USE_THREAD \
                  -I$(CURDIR)/Sources -I$(CURDIR)/Resources/PlayerIcons \
                  -I$(WEBP_DIR) -I$(WEBP_DIR)/src -I$(TORRENT_DIR)/include \
                  -F$(VLCKIT_PARENT) -Wno-error
StremIOS_OBJCFLAGS = -Werror=unguarded-availability -Werror=unguarded-availability-new \
                     -Wno-error=deprecated-declarations

# MobileVLCKit 3.1.5 leaves these libc++/archive/iconv/zlib dependencies to
# the host app (the removed Xcode project passed them as OTHER_LDFLAGS).
StremIOS_LDFLAGS = -F$(VLCKIT_PARENT) -lbz2 -lc++ -lz -liconv \
                   -L$(TORRENT_DIR)/lib \
                   -ltransmission -levent -levent_pthreads -lcurl -lssl -lcrypto \
                   -lminiupnp -lnatpmp -ldht -lutp

StremIOS_INSTALL_PATH = /Applications

# Jailbroken devices: run outside the app sandbox so downloads can use the
# shared Documents folder at /var/mobile/Documents.
StremIOS_CODESIGN_FLAGS = -S$(CURDIR)/Resources/StremIOS.entitlements

# Copy only runtime files. DemoCatalog.json, SVG sources and GeneratedIcons.h are
# development inputs and stay out of the installed app.
StremIOS_RESOURCE_FILES = Resources/Info.plist Resources/ThirdPartyNotices.txt \
                          $(wildcard Resources/Icon*.png) $(wildcard Resources/Default*.png)

include $(THEOS_MAKE_PATH)/application.mk
