import "core/shop_language.dart";
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'features/notifications/data/reminder_service.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait<void>([
    Firebase.initializeApp().then<void>((_) {}),
    appThemeController.load(),
    languages.load(),
  ]);
  runApp(const ProviderScope(child: SATradersApp()));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await ReminderService.initialize();
    } catch (error, stack) {
      FlutterError.reportError(FlutterErrorDetails(exception:error,stack:stack));
    }
  });
}
