// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-e1237aac8bd34022',
  fingerprint: 'e1237aac8bd34022eb20f6a1500d9a6626cfca5eea395a9bdff9dab0fbffab49',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': '02f4bea94dd7e3fe9dae77c33e033ff85738a903f16b65c9c664f8ae804ec0a3',
      'linux-x64-librust_http.so': '029db00a9b7e16e608b9c5d8fd1cad5c361f2b7a7f5a842d5cd6a9e7302f0b2a',
      'macos-arm64-librust_http.dylib': '19124842c3f588d84d8b7f5ce14d9ad2d31565148b2990e32b33cad883f37b1a',
      'macos-x64-librust_http.dylib': '1f8b25ba64d004229f6aa0cd852f0e04f3ea59fa6311e1a57ef92be454dc62bd',
      'windows-x64-rust_http.dll': '07f23d138d6167d2e42945a7e9c38643d8e54b4fdbc33d66349a9dff6abee368',
  },
);
