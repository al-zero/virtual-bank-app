import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';

/// The last few people paid from this device, newest first, for one-tap repeat transfers.
/// Only the account number, currency and the server's masked name are kept.
class RecentRecipients {
  RecentRecipients(this._prefs);

  final SharedPreferences _prefs;

  static const _key = 'recent_recipients';
  static const max = 5;

  List<Recipient> load() {
    try {
      final raw = _prefs.getString(_key);
      if (raw == null) return const [];
      return [for (final r in jsonDecode(raw) as List) Recipient.fromJson(r as Map<String, dynamic>)];
    } catch (_) {
      return const []; // Corrupt or old format: start again.
    }
  }

  Future<void> add(Recipient r) async {
    final list = [r, ...load().where((x) => x.accountNumber != r.accountNumber)].take(max);
    await _prefs.setString(
      _key,
      jsonEncode([
        for (final x in list) {'accountNumber': x.accountNumber, 'currency': x.currency, 'holderName': x.holderName},
      ]),
    );
  }

  Future<void> clear() => _prefs.remove(_key);
}
