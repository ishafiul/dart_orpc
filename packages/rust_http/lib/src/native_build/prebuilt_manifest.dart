// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-32a09623cca43663',
  fingerprint: '32a09623cca43663519a44a81cbb79e1678c9c5154cb66b2f307af5650180fd2',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': '1d40c2548a968833fc88b21b1c2d89c8ccf857d18d4281e22f7625747c50f251',
      'linux-x64-librust_http.so': '3b12a30c268200a66c76091e9da3660befe547d55396ef53244a3c85ff07568f',
      'macos-arm64-librust_http.dylib': '3618593babf76555c6e9362e8d48a4f82cf6301de3b2f9e6240a04c3cecccb7b',
      'macos-x64-librust_http.dylib': '3d08b65284dae035a6844278582794b1dc1d7d628f6fa49f06c0dfe7337af962',
      'windows-x64-rust_http.dll': 'f318fe2a41fef1625b169bba2f458505d2bb99188b5deb0fbd3c30d6b8b05305',
  },
);
