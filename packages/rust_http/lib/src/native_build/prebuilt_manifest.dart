// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-fed6ba8c8335c698',
  fingerprint: 'fed6ba8c8335c6984bf38975eeb0e2398cbd5ad1dc7a9027401e9da007a64449',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': 'e168df93aa3c1535ce5dffe81c2ac44a6b9c352051c7e0c434b7ec361c209286',
      'linux-x64-librust_http.so': '3ea9ff253f4aebfb5bf11f82b15a3747fa0d938541ef6ba4cb737045a770a056',
      'macos-arm64-librust_http.dylib': '80e596d404b481b4142fc6239fd8b774d8090a3a8226bd2a5455406da1fca8e2',
      'macos-x64-librust_http.dylib': '4b5d76d8ec6eb1e558da16219cd4ecd100cf87bb6e87b831a4814eec46bc0101',
      'windows-x64-rust_http.dll': 'ca7b313f40b50edbc0a774996afecdff6fa090664fe621fb1546bee1954c6840',
  },
);
