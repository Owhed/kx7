load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# MusicPro: listening statistics, the stats screen and client-side Pro switches.
# No Telegram dependencies on purpose: the app hooks into it from SharedMediaPlayer and Settings.
swift_library(
    name = "MusicPro",
    module_name = "MusicPro",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    deps = [
    ],
    visibility = [
        "//visibility:public",
    ],
)
