# The app's commands. Content is each flavor's seed, pinned in content.lock (ARQ-14).
#
#   make seed      pins both seeds from the live environments (content.lock, seed/<flavor>/)
#   make fetch     downloads and checks the pinned seeds into assets/seed/
#   make test      the dictionary pipeline's tests and the app's (analyze + flutter test)
#   make build     release builds for Android and iOS (unsigned)

CONTENT ?= ../postilla-content

.PHONY: all seed fetch test test-content test-app test-device analyze build build-ios build-android run clean

all: test

# Pins prod from production and dev from staging: the feed, dict/latest, the list bodies.
seed:
	dart run tool/make_seed.dart

# Downloads exactly what content.lock pins, checking every sha256.
fetch:
	dart run tool/fetch_content.dart

test: test-content test-app

test-content:
	cd $(CONTENT) && zig build test

test-app: fetch analyze
	flutter test

# On a simulator or device with the real platform channels: `make test-device DEVICE=<id>`
# (`flutter devices` lists them). Narration's sound against the marked text (LEI-15).
test-device: fetch
	flutter test integration_test --flavor dev -d $(DEVICE)

analyze:
	dart analyze

build: build-android build-ios

build-android: fetch
	flutter build apk --release --flavor prod

build-ios: fetch
	flutter build ios --release --no-codesign

# The `dev` flavor (staging's seed, syncing from staging) installs beside prod as
# com.kaiodelphino.postilla.dev.
run: fetch
	flutter run --flavor dev

clean:
	flutter clean
	rm -rf assets/seed
