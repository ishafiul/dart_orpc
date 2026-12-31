## 0.1.0-dev.8

 - **FIX**: describe every package, link its documentation and add an example.

## 0.1.0-dev.7

 - **FEAT**(auth,core,http): limit procedures by caller over every transport.

## 0.1.0-dev.6

 - Update a dependency to the latest release.

## 0.1.0-dev.5

 - Update a dependency to the latest release.

## 0.1.0-dev.4

 - **FIX**(auth): reject a jti that is not a string and accept the latest exp.
 - **FIX**(auth): keep key material out of JWK errors.
 - **FIX**(auth): use JWKS keys that have no alg or share a kid.
 - **FIX**(auth): bound how long and how often RemoteJwks fetches.
 - **FEAT**(auth): add an optional mode to the JWT and API key guards.
 - **FEAT**(auth): add a JWT signer to pair with JwtVerifier.hmac.

## 0.1.0-dev.3

 - **FEAT**(auth): Let apps define permission matching and their own declarative policies.
 - **FEAT**(dart_orpc_auth): Add @RequirePermissions and a PermissionGuard that fails closed.
 - **FEAT**(dart_orpc_auth): Keep a principal that is already bound in the JWT and API key guards.

## 0.1.0-dev.2

 - **FIX**(dart_orpc_auth): Declare the test key pairs as false secrets so the package can publish.
 - **FEAT**(dart_orpc_auth): Add JWT and API key guards with JWKS key resolution.

