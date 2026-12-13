# flutter_web_client

A minimal Flutter web app that imports only `basic_app_contract`, the contract
package that `apps/basic_app`'s build generates. CI runs `flutter build web` on
it, so a change that makes the contract package import server code fails there.

It is not a member of the Dart workspace: the workspace must resolve with the
plain Dart SDK.

```sh
dart run melos run generate          # from the repository root; writes the
                                     # contract package's git-ignored lib/
cd examples/flutter_web_client
flutter build web
flutter run -d chrome --dart-define=API_URL=http://127.0.0.1:3000
```

The app logs in as the demo user that `dart run apps/client_app/bin/client.dart`
creates. The server must allow the app's origin through CORS.
