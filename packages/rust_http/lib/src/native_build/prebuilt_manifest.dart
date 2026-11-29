// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-526a35bcdba34f34',
  fingerprint: '526a35bcdba34f34ad52e8ed9c84f53eaca971d5b56cbea0d43ef9b5b0dbf0cd',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': 'c02fd7bec18021cc9d27e3019069ce2430afb9731ca0ca2112c28b0d502a652f',
      'linux-x64-librust_http.so': '3b96fdea85d11c2372277fe847ea5cda729007e7dee2c00dc5da40c3d30a615a',
      'macos-arm64-librust_http.dylib': 'dd18978ba3b12b26611f2a7278d2a759b0b8b8cda5265e7fe183e356f06812eb',
      'macos-x64-librust_http.dylib': '95d25f59dfac48cdbcb894fc396c85dee961e111dea9d284cecfd7caf01edf12',
      'windows-x64-rust_http.dll': '7c58105c54c0e1c0fa3d22abf5e7debd0bebee4e2288ddbeec26d00a9d555d7d',
  },
);
