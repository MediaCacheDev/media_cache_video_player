# media_cache_video_player
#
#   make get            pub get in every package and the example
#   make analyze        flutter analyze everywhere
#   make test           unit tests of the three packages
#   make pigeon         regenerate the players' pigeon code, formatted as flutter/packages does
#   make publish-local  publish the packages to the local unpub registry
#   make publish-dry-run  validate the packages for pub.dev, upload nothing
#   make publish        publish the packages to pub.dev (after media_cache)
#   make e2e-android    integration tests on a running Android emulator (DEVICE=…)
#   make e2e-ios        integration tests on a booted iOS simulator (DEVICE=…)
#
# Packages resolve from the local unpub registry that media-cache runs
# (`make unpub-start publish-local-pub` there), which also proxies pub.dev, so
# they can be tested against an unreleased media_cache. PUB_REGISTRY=https://pub.dev
# resolves from pub.dev instead; `make publish` always publishes to pub.dev.

PUB_REGISTRY ?= http://localhost:4000
MEDIA_CACHE ?= $(HOME)/code/media-cache
DEVICE ?=

PACKAGES := media_cache_video_player media_cache_video_player_android media_cache_video_player_avfoundation
PLAYERS := media_cache_video_player_android media_cache_video_player_avfoundation
TESTS := integration_test/player_test.dart

# flutter/packages formats Kotlin with this ktfmt, at its default style.
KTFMT_VERSION := 0.46
KTFMT := .tools/ktfmt-$(KTFMT_VERSION)-jar-with-dependencies.jar

export PUB_HOSTED_URL := $(PUB_REGISTRY)

.PHONY: get analyze test pigeon publish-local publish-dry-run publish e2e-android e2e-ios

get:
	@for p in $(PACKAGES); do (cd packages/$$p && flutter pub get) || exit 1; done
	cd example && flutter pub get

analyze: get
	@for p in $(PACKAGES); do (cd packages/$$p && flutter analyze) || exit 1; done
	cd example && flutter analyze

test: get
	@for p in $(PACKAGES); do (cd packages/$$p && flutter test) || exit 1; done

# Each player pins pigeon to the version upstream generated with, so a
# regeneration changes only what our pigeons/ edits change.
pigeon: $(KTFMT)
	cd packages/media_cache_video_player_android && dart run pigeon --input pigeons/messages.dart \
	  && dart format lib/src/messages.g.dart \
	  && java -jar ../../$(KTFMT) $$(git ls-files 'android/**/Messages.kt')
	cd packages/media_cache_video_player_avfoundation && dart run pigeon --input pigeons/video_player_plugin_messages.dart \
	  && dart format lib/src/video_player_plugin_messages.g.dart \
	  && xcrun swift-format -i $$(git ls-files '**/VideoPlayerPluginMessages.g.swift')

$(KTFMT):
	mkdir -p .tools
	curl -fL -o $@ https://repo1.maven.org/maven2/com/facebook/ktfmt/$(KTFMT_VERSION)/$(notdir $@)

publish-local:
	scripts/publish_local.sh

publish-dry-run:
	scripts/publish_pub.sh --dry-run

publish:
	scripts/publish_pub.sh

# The tests fetch from media-cache's test server on port 4567, and the app
# installs the packages from the local registries, as a user's app would:
# `make publish-local` here, and in media-cache `make build-aar` (Android) or
# `make publish-local-spm` (iOS).
define check_server
	@curl -sf -o /dev/null http://localhost:4567/media/manifest.json || { \
	  echo "Start the test server: node $(MEDIA_CACHE)/test-server/index.js" >&2; exit 1; }
endef

e2e-android:
	$(check_server)
	cd example && for t in $(TESTS); do flutter test $$t $(if $(DEVICE),-d $(DEVICE)) || exit 1; done

e2e-ios:
	$(check_server)
	$(MEDIA_CACHE)/scripts/build_spm_local.sh --mirror example/ios
	cd example && for t in $(TESTS); do flutter test $$t $(if $(DEVICE),-d $(DEVICE)) || exit 1; done
