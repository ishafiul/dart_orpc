import 'package:dart_orpc/dart_orpc.dart';

const partnerApiKey = 'partner-key-for-tests';
const partnerHeader = 'x-partner-key';
const _partnerName = 'acme';

final class Partner {
  const Partner(this.name);

  final String name;
}

const partnerKey = RpcContextKey<Partner>('basic_app.partner');

final class PartnerKeyGuard extends ApiKeyAuthGuard<Partner> {
  final ApiKeySet<Partner> _keys = ApiKeySet({
    partnerApiKey: const Partner(_partnerName),
  });

  @override
  RpcContextKey<Partner> get principalKey => partnerKey;

  @override
  RpcCredentialSource get keySource =>
      const HeaderCredentialSource(partnerHeader);

  @override
  Partner? principal(String apiKey, RpcContext context) => _keys[apiKey];
}

@ApiKeyAuth(guard: PartnerKeyGuard, header: partnerHeader, scheme: 'partnerKey')
@UseGuards([PartnerKeyGuard])
@Controller('partner')
final class PartnerController {
  @RpcMethod(name: 'whoAmI', path: RestMapping.get('/partner/me'))
  String whoAmI(RpcContext context) => context.requireBinding(partnerKey).name;
}

@Module(controllers: [PartnerController], providers: [PartnerKeyGuard])
final class PartnerModule {
  const PartnerModule();
}
