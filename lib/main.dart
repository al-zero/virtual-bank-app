import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual_bank_app/app.dart';
import 'package:virtual_bank_app/core/api/api_client.dart';
import 'package:virtual_bank_app/core/config/app_config.dart';
import 'package:virtual_bank_app/core/storage/token_storage.dart';
import 'package:virtual_bank_app/core/theme/theme_preferences.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/payments/recent_recipients.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Preferences are loaded before runApp so the saved light/dark choice applies on the first frame.
  final prefs = await SharedPreferences.getInstance();
  final tokens = SecureTokenStorage();
  final api = ApiClient(baseUrl: AppConfig.baseUrl, tokenStorage: tokens);

  runApp(
    VirtualBankApp(
      authRepository: AuthRepository(api, tokens),
      bankRepository: BankRepository(api),
      recentRecipients: RecentRecipients(prefs),
      themePreferences: ThemePreferences(prefs),
    ),
  );
}
