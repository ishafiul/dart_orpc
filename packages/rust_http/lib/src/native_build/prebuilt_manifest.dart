// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-a88cf89b613ce91f',
  fingerprint: 'a88cf89b613ce91f4ce7e7a3950977ae0715163a32c0bc1f58417080402fcfe5',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': '98fa6c8c4643eff230d50ce84e437ea773ef952952533c04227abfa23433ef87',
      'linux-x64-librust_http.so': 'a77bbc69de8136b0c93154ea5cb564ada887122f9ce84ef3e195a9896b28e18e',
      'macos-arm64-librust_http.dylib': '48108a17a305e747e08fe16f185c11de024340dadb9e07814acdcbe4c9c69cad',
      'macos-x64-librust_http.dylib': '401e2d6559e7f9019a060ee436597f62060346229d82b94eb94c8655b24c5f8b',
      'windows-x64-rust_http.dll': '75b34bba7ba684cf0f070fadf5105769dd8916a842e9e1dbf2f90aaf9a8f2090',
  },
);
