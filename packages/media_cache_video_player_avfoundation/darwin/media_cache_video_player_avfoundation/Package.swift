// swift-tools-version: 5.9

// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import PackageDescription

let package = Package(
  name: "media_cache_video_player_avfoundation",
  platforms: [
    .iOS("15.0")
  ],
  products: [
    .library(name: "media-cache-video-player-avfoundation", targets: ["media_cache_video_player_avfoundation"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework"),
    .package(url: "https://github.com/MediaCacheDev/media-cache", "1.0.0"..<"2.0.0"),
  ],
  targets: [
    .target(
      name: "media_cache_video_player_avfoundation",
      dependencies: [
        "media_cache_video_player_avfoundation_objc",
        .product(name: "FlutterFramework", package: "FlutterFramework"),
        .product(name: "MediaCacheKit", package: "media-cache"),
      ],
      resources: [
        .process("Resources")
      ]
    ),
    .target(
      name: "media_cache_video_player_avfoundation_objc",
      dependencies: [
        .target(name: "media_cache_video_player_avfoundation_ios", condition: .when(platforms: [.iOS]))
      ],
      cSettings: [
        .headerSearchPath("include/media_cache_video_player_avfoundation")
      ]
    ),
    .target(
      name: "media_cache_video_player_avfoundation_ios",
      cSettings: [
        .headerSearchPath(
          "../media_cache_video_player_avfoundation_objc/include/media_cache_video_player_avfoundation_objc")
      ]
    ),
  ]
)
