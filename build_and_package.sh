#!/bin/bash

dart build cli -t bin/fluxer_selfbot.dart -o build/release
makeself --quiet --tar-quietly --zstd build/release/bundle/ build/release/bundle/fluxer_selfbot "Fluxer Selfbot" ./bin/fluxer_selfbot