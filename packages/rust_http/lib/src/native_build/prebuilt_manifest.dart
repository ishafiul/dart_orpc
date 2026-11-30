// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-70f928c6c4e1fbc9',
  fingerprint: '70f928c6c4e1fbc910d57dacc2a12afa73f3cfd9f2aab35fcc29d592205f28b8',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': '50cd17ae17fb83c48c8cb692175e8ef03b9430815a2a6b5e2ddae4dbb0e5e89c',
      'linux-x64-librust_http.so': '2132a0928e15e47996cfbac8ea841b67131b9c6de08a29a3a75602c8ca8172ce',
      'macos-arm64-librust_http.dylib': '11c25250febb426cef4a046f2bcf1c8d0092e5036c3dd731bb0e130820b52b86',
      'macos-x64-librust_http.dylib': '36100bc87c028bd511e9b78344f2113835236e40180499eb41d337fa43d22776',
      'windows-x64-rust_http.dll': 'a8eadd662ea10d8214cbf3cc3997827fcbb1d000842800da5efb2465ed3a9354',
  },
);
