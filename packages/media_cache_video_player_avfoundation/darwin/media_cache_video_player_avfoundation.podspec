#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html
#
Pod::Spec.new do |s|
  s.name             = 'media_cache_video_player_avfoundation'
  s.version          = '0.0.1'
  s.summary          = 'video_player_avfoundation, streaming through media-cache'
  s.description      = <<-DESC
The iOS implementation of video_player used by media_cache_video_player.
Downloaded by pub (not CocoaPods).
                       DESC
  s.homepage         = 'https://mediacache.dev'
  s.license          = { :type => 'BSD', :file => '../LICENSE' }
  s.author           = { 'Daniel Kasprowicz' => '9932671+danielkpl2@users.noreply.github.com' }
  s.source           = { :http => 'https://github.com/MediaCacheDev/media_cache_video_player/tree/main/packages/media_cache_video_player_avfoundation' }
  s.documentation_url = 'https://pub.dev/packages/media_cache_video_player'
  s.source_files = 'media_cache_video_player_avfoundation/Sources/media_cache_video_player_avfoundation{,_objc}/**/*.{h,m,swift}'
  s.ios.source_files = 'media_cache_video_player_avfoundation/Sources/media_cache_video_player_avfoundation_ios/*'
  s.public_header_files = 'media_cache_video_player_avfoundation/Sources/media_cache_video_player_avfoundation_objc/include/**/*.h'
  s.ios.dependency 'Flutter'
  s.dependency 'MediaCacheKit', '>= 1.0.0', '< 2.0'
  s.ios.deployment_target = '15.0'
  # MediaCacheKit and CMediaCache are static xcframeworks, which CocoaPods won't link into a
  # dynamic framework under Flutter's default use_frameworks!.
  s.static_framework = true
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
  s.xcconfig = {
    'LIBRARY_SEARCH_PATHS' => '$(TOOLCHAIN_DIR)/usr/lib/swift/$(PLATFORM_NAME)/ $(SDKROOT)/usr/lib/swift',
    'LD_RUNPATH_SEARCH_PATHS' => '/usr/lib/swift',
  }
  s.resource_bundles = {'media_cache_video_player_avfoundation_privacy' => ['media_cache_video_player_avfoundation/Sources/media_cache_video_player_avfoundation/Resources/PrivacyInfo.xcprivacy']}
end
