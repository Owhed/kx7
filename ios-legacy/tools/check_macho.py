#!/usr/bin/env python3
"""Checks that a Mach-O binary can run on iOS 6: armv7, minimum iOS version 6.x or lower, no load commands that only
iOS 12+ dyld knows, and only libraries/frameworks that exist on iOS 6. Usage: check_macho.py <binary>"""
import struct
import sys

LC_REQ_DYLD = 0x80000000
LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB = 0x0C, 0x18 | LC_REQ_DYLD
LC_VERSION_MIN_IPHONEOS, LC_BUILD_VERSION = 0x25, 0x32
LC_DYLD_CHAINED_FIXUPS, LC_DYLD_EXPORTS_TRIE = 0x34 | LC_REQ_DYLD, 0x33 | LC_REQ_DYLD
CPU_TYPE_ARM, CPU_SUBTYPE_ARM_V7 = 12, 9

# frameworks/libraries the iOS 6 client may link: what iOS 6.1 ships and the app needs
IOS6_FRAMEWORKS = {
    "Foundation", "UIKit", "CoreGraphics", "QuartzCore", "CoreFoundation", "Security", "SystemConfiguration",
    "CFNetwork", "AudioToolbox", "AVFoundation", "CoreAudio", "CoreMedia", "CoreVideo", "AssetsLibrary",
    "MobileCoreServices", "ImageIO", "CoreText", "AddressBook", "AddressBookUI", "MediaPlayer", "CoreLocation",
    "MapKit", "MessageUI", "OpenGLES", "Accelerate",
}
IOS6_LIBS = {"libSystem.B.dylib", "libobjc.A.dylib", "libz.1.dylib", "libsqlite3.dylib", "libc++.1.dylib",
             "libc++abi.dylib", "libgcc_s.1.dylib", "libiconv.2.dylib", "libxml2.2.dylib", "libstdc++.6.dylib"}


def fail(message):
    print("error: " + message)
    sys.exit(1)


def slices(data):
    magic = struct.unpack(">I", data[:4])[0]
    if magic in (0xCAFEBABE,):
        count = struct.unpack(">I", data[4:8])[0]
        for i in range(count):
            cputype, subtype, offset, size, _ = struct.unpack(">iiIII", data[8 + i * 20:28 + i * 20])
            yield cputype, subtype & 0xFFFFFF, data[offset:offset + size]
    else:
        cputype, subtype = struct.unpack("<ii", data[4:12])
        yield cputype, subtype & 0xFFFFFF, data


def check_slice(data):
    magic, cputype, subtype, filetype, ncmds, sizeofcmds, flags = struct.unpack("<IiiIIII", data[:28])
    if magic != 0xFEEDFACE:
        fail("not a 32-bit little-endian Mach-O slice (magic %#x)" % magic)
    offset = 28
    version_min = None
    for _ in range(ncmds):
        cmd, size = struct.unpack("<II", data[offset:offset + 8])
        if cmd == LC_VERSION_MIN_IPHONEOS:
            version = struct.unpack("<I", data[offset + 8:offset + 12])[0]
            version_min = (version >> 16, (version >> 8) & 0xFF)
        elif cmd == LC_BUILD_VERSION:
            fail("LC_BUILD_VERSION: iOS 6 dyld does not understand it (deployment target too new?)")
        elif cmd in (LC_DYLD_CHAINED_FIXUPS, LC_DYLD_EXPORTS_TRIE):
            fail("chained fixups: iOS 6 dyld cannot load this binary")
        elif cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            name_offset = struct.unpack("<I", data[offset + 8:offset + 12])[0]
            name = data[offset + name_offset:offset + size].split(b"\0")[0].decode()
            weak = cmd == LC_LOAD_WEAK_DYLIB
            print("  links %s%s" % (name, " (weak)" if weak else ""))
            if name.startswith("/System/Library/Frameworks/"):
                framework = name.split("/")[4].rsplit(".", 1)[0]
                if framework not in IOS6_FRAMEWORKS and not weak:
                    fail("%s is not available on iOS 6" % framework)
            elif name.startswith("/usr/lib/"):
                if name.split("/")[-1] not in IOS6_LIBS and not weak:
                    fail("%s is not available on iOS 6" % name)
            else:
                fail("unexpected library %s" % name)
        offset += size
    if version_min is None:
        fail("no LC_VERSION_MIN_IPHONEOS")
    print("  minimum iOS %d.%d" % version_min)
    if version_min > (6, 1):
        fail("minimum iOS %d.%d is above 6.1" % version_min)


def main():
    data = open(sys.argv[1], "rb").read()
    found_armv7 = False
    for cputype, subtype, slice_data in slices(data):
        print("slice cputype=%d subtype=%d" % (cputype, subtype))
        if cputype == CPU_TYPE_ARM and subtype == CPU_SUBTYPE_ARM_V7:
            found_armv7 = True
            check_slice(slice_data)
    if not found_armv7:
        fail("no armv7 slice")
    print("ok: the binary can run on iOS 6 (armv7)")


if __name__ == "__main__":
    main()
