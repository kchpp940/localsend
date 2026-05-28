import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/provider/network/server/server_utils.dart';
import 'package:localsend_app/util/simple_server.dart';
import 'package:mockito/annotations.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

@GenerateNiceMocks([
  MockSpec<PersistenceService>(),
  MockSpec<SharedPreferences>(),
  MockSpec<ServerUtils>(),
  MockSpec<HttpRequest>(),
  MockSpec<Ref>(),
])
void main() {}
