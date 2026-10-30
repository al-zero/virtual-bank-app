// Renders the logo PNGs used by the app icon and the native launch screen, from the same
// painter the app draws with, so they always match.
//
// After changing the logo, run:
//   flutter test tool/render_brand_assets_test.dart
//   dart run flutter_launcher_icons
//   dart run flutter_native_splash:create
//
// It lives outside test/ so the normal `flutter test` run does not rewrite the assets.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_bank_app/shared/widgets/app_logo.dart';

Future<void> _render(String name, int canvasSize, void Function(Canvas canvas) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final image = await recorder.endRecording().toImage(canvasSize, canvasSize);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('assets/brand/$name')..createSync(recursive: true);
  file.writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render brand assets', () async {
    const icon = 1024;
    // iOS and legacy Android icons: full-bleed square, the OS rounds the corners.
    await _render('app_icon.png', icon, (c) => AppLogoPainter(cornerRadius: 0).paint(c, const Size.square(1024)));
    // Android adaptive icon: gradient layer plus a "V" shrunk into the mask's safe zone.
    await _render(
      'app_icon_background.png',
      icon,
      (c) => AppLogoPainter.paintTile(c, const Size.square(1024), cornerRadius: 0),
    );
    await _render(
      'app_icon_foreground.png',
      icon,
      (c) => AppLogoPainter(showTile: false, cornerRadius: 0, markScale: 0.62).paint(c, const Size.square(1024)),
    );

    // Launch screen: the splash page draws the logo at 112 logical px; the PNG is 4x density.
    const logo = 448.0;
    await _render('splash_logo.png', 448, (c) => AppLogoPainter().paint(c, const Size.square(logo)));
    // Android 12+: 960px canvas, content must fit a 640px circle (448px tile diagonal is 634px).
    await _render('splash_logo_android12.png', 960, (c) {
      c.translate((960 - logo) / 2, (960 - logo) / 2);
      AppLogoPainter().paint(c, const Size.square(logo));
    });
  });
}
