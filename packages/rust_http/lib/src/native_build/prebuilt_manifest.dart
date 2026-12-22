// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-9144874c528a2169',
  fingerprint: '9144874c528a2169511c688dd0acfd91b3f46cda71c83dd6cfa4062cbd757345',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': '125c80dd07c6a5e58ad5c8e892dbd213c5034b44d6ce34f32bdbcb72270b20be',
      'linux-x64-librust_http.so': '3e6f27b682a40dc16b30622b4baf822ca0993b62c464a2959f1a07d40b132f3f',
      'macos-arm64-librust_http.dylib': '0c9e5b98350aaecbf3e082102d5c4ea40ab6c6cd0f153ec9cd497891904f0f5a',
      'macos-x64-librust_http.dylib': 'ce5d04a90937ff757d8808044739778e5efe34e061d60ebcc0885ec518fc38e0',
      'windows-x64-rust_http.dll': '5ffcc4d65fa20a5c41932f94bcd30341b2672d7f7464a28f281914f3791fa426',
  },
);
