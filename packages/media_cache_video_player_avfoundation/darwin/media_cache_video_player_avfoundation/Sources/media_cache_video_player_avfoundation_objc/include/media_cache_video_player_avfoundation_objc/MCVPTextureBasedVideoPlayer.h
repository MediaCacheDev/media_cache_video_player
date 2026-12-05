// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

@import AVFoundation;

#import "MCVPDisplayLink.h"
#import "MCVPFrameUpdater.h"
#import "MCVPVideoPlayer.h"
#import "MCVPVideoPlayer_Internal.h"
#import "MCVPViewProvider.h"

NS_ASSUME_NONNULL_BEGIN

/// A subclass of MCVPVideoPlayer that adds functionality related to texture-based view as a way of
/// displaying the video in the app. It manages the CALayer associated with the Flutter view,
/// updates frames, and handles display link callbacks.
/// If you need to display a video using platform view, use MCVPVideoPlayer instead.
@interface MCVPTextureBasedVideoPlayer : MCVPVideoPlayer <FlutterTexture>
/// Initializes a new instance of MCVPTextureBasedVideoPlayer with the given player item,
/// frame updater, display link, AV factory, and view provider.
- (instancetype)initWithPlayerItem:(NSObject<MCVPAVPlayerItem> *)item
                      frameUpdater:(MCVPFrameUpdater *)frameUpdater
                       displayLink:(NSObject<MCVPDisplayLink> *)displayLink
                         avFactory:(id<MCVPAVFactory>)avFactory
                      viewProvider:(NSObject<MCVPViewProvider> *)viewProvider;

/// Sets the texture Identifier for the frame updater. This method should be called once the texture
/// identifier is obtained from the texture registry.
- (void)setTextureIdentifier:(int64_t)textureIdentifier;
@end

NS_ASSUME_NONNULL_END
