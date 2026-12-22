## 0.1.0-dev.3

 - **FEAT**(auth): Let apps define permission matching and their own declarative policies.
 - **FEAT**(dart_orpc_auth): Add @RequirePermissions and a PermissionGuard that fails closed.
 - **FEAT**(dart_orpc_auth): Keep a principal that is already bound in the JWT and API key guards.

## 0.1.0-dev.2

 - **FIX**(dart_orpc_auth): Declare the test key pairs as false secrets so the package can publish.
 - **FEAT**(dart_orpc_auth): Add JWT and API key guards with JWKS key resolution.

