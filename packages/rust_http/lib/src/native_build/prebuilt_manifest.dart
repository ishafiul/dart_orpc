// The prebuilt native libraries this version of rust_http downloads.
//
// Written by `dart run tool/prebuilt.dart update` after the rust_http
// prebuilt workflow has published a release. Do not edit by hand.

import 'prebuilt_release.dart';

/// The release whose libraries match this package's Rust sources, or null
/// when none has been published yet.
const PrebuiltRelease? prebuiltRelease = PrebuiltRelease(
  tag: 'rust_http-native-326efeaaeacc478f',
  fingerprint: '326efeaaeacc478ffe983fb012c5096b0d17b95b39eb4a5538c926db5d05ed78',
  sha256ByAsset: {
      'linux-arm64-librust_http.so': 'b3498067a42f88d74766abc5237fc123f2997bb357c49700b640748cd2e9746b',
      'linux-x64-librust_http.so': '7e8ee3b914ecc54254f89438f5ad56a5c1ce634de4fc378dce5aba6e006faffe',
      'macos-arm64-librust_http.dylib': '2f90daa9c5c76cf87c822c390f544a29ff3b72c889ed4884b96bda6d5f88927a',
      'macos-x64-librust_http.dylib': '048fb8190fd00edca81eed228c16c9c4f527b9942a61b958832f441e883ed70a',
      'windows-x64-rust_http.dll': 'd1b92b7fbfe5d90c7393a7fad9ab7bd8518ef1964ce3232b2ef7e0eecf7e25a9',
  },
);
