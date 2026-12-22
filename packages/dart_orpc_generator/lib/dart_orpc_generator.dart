library dart_orpc_generator;

import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import 'src/contract_package/contract_package_options.dart';
import 'src/contract_package_builder.dart';
import 'src/rpc_dto_field_ref_generator.dart';
import 'src/rpc_error_details_generator.dart';
import 'src/rpc_module_generator.dart';
import 'src/typescript/typescript_client_options.dart';
import 'src/typescript_client_builder.dart';

Builder dartOrpcBuilder(BuilderOptions options) => SharedPartBuilder([
  RpcDtoFieldRefGenerator(),
  RpcErrorDetailsGenerator(),
], 'dart_orpc');

Builder dartOrpcModuleBuilder(BuilderOptions options) =>
    LibraryBuilder(RpcModuleGenerator(), generatedExtension: '.orpc.dart');

/// Writes a browser-safe contract package (DTOs and typed clients) into the
/// `output` directory of a server package, `contract/` by default. Off until
/// `package_name` is set.
Builder dartOrpcContractBuilder(BuilderOptions options) =>
    ContractPackageBuilder(ContractPackageOptions.fromBuilderOptions(options));

/// Writes a TypeScript client for a server package's procedures. Off until
/// `root_module` is set.
Builder dartOrpcTypeScriptBuilder(BuilderOptions options) =>
    TypeScriptClientBuilder(
      TypeScriptClientOptions.fromBuilderOptions(options),
    );
