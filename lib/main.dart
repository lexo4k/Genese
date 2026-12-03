import 'package:telaviva/app/app.dart';
import 'package:telaviva/bootstrap.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  await bootstrap(() async {
    final prefs = await SharedPreferences.getInstance();
    return App(preferences: prefs);
  });
}
