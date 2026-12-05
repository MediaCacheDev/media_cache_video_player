// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#import "../media_cache_video_player_avfoundation_objc/include/media_cache_video_player_avfoundation_objc/MCVPNativeVideoView.h"

#import <AVFoundation/AVFoundation.h>

@interface MCVPPlayerView : UIView
@end

@implementation MCVPPlayerView
+ (Class)layerClass {
  return [AVPlayerLayer class];
}

- (void)setPlayer:(AVPlayer *)player {
  [(AVPlayerLayer *)[self layer] setPlayer:player];
}
@end

@interface MCVPNativeVideoView ()
@property(nonatomic) MCVPPlayerView *playerView;
@end

@implementation MCVPNativeVideoView
- (instancetype)initWithPlayer:(AVPlayer *)player {
  if (self = [super init]) {
    _playerView = [[MCVPPlayerView alloc] init];
    [_playerView setPlayer:player];
  }
  return self;
}

- (MCVPPlayerView *)view {
  return self.playerView;
}
@end
