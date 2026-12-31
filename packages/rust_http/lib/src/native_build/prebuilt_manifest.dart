// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-0c8e430d070bcda6',
  fingerprint:
      '0c8e430d070bcda6ed0795106b4d2e88d4e213ae763780a6cb70ca460f71b1ec',
  sha256ByAsset: {
    'linux-arm64-librust_http.so':
        'f497a2cf33e4bae807e5d46f796897753aca278faaebf99e0eba90ce23fd78e4',
    'linux-x64-librust_http.so':
        '49d32cc9d3bbcba5ffb0e7c251b7966000fff111f6dc752dfd2b2db10056614c',
    'macos-arm64-librust_http.dylib':
        'b60fa57e01cfd547784ff5d873ba34fc2012cd3804fa4f7a1959328abacdeee5',
    'macos-x64-librust_http.dylib':
        '10ee7751378704b184ef4cd8a8c5248a749e281fb1361cd62e6e12265a8040c4',
    'windows-x64-rust_http.dll':
        'fdbdb21921a5a0aedcf207bfe2890241eb3132052d0d3f6cfc5cb4b2c01e87ef',
  },
);
