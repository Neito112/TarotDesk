import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_desk_flutter/main.dart';

void main() {
  test('gate khoi cuon mem toi xop anh mau, lop nen sau giao dien', () {
    final shader =
        File('lib/presentation/widgets/shaders/mist.frag').readAsStringSync();
    final widget = File('lib/presentation/widgets/smoke_particle_effect.dart')
        .readAsStringSync();
    final mainSource = File('lib/main.dart').readAsStringSync();
    final reading = File('lib/presentation/screens/new_reading_screen.dart')
        .readAsStringSync();
    final pubspec = File('pubspec.yaml').readAsStringSync();
    // Ky thuat moi theo anh mau Tien duyet: ba lop puff mem chong nhau,
    // erosion FBM xoay quanh tam tung puff (swirl), tu do bong the tich
    // tren sang duoi toi. Khong con truong mat do FBM phu deu man xam.
    expect(shader, contains('runtime_effect.glsl')); expect(shader, contains('out vec4 fragColor')); expect(shader, contains('vec2 puffLayer'));
    expect(shader, contains('float erode'));
    expect(shader, contains('vec2 rotate2'));
    expect(shader, contains('float shade'));
    expect(shader, contains('float fbm'));
    expect(shader, contains('float valueNoise'));
    // Khong alpha san: ngoai dam khoi alpha bang 0, nen go/la giu mau that.
    expect(shader, contains('kAlphaFloor = 0.0'));
    expect(shader, contains('kCentreClear'));
    expect(shader, isNot(contains('kAlphaRange')));
    expect(shader, isNot(contains('warpA')));
    expect(shader, isNot(contains('warpB')));
    final shaderLower = shader.toLowerCase();
    expect(shaderLower, isNot(contains('wisp')));
    // Chuyen dong chi theo sin/cos pha: lap 120 giay lien mach.
    expect(shader, contains('sin(uPhase'));
    expect(shader, contains('cos(uPhase'));
    // GATE LOP: khoi DUOI child, chi troi tren nen ban sau the/nut/chu/la,
    // bi the che dung, tuyet doi khong phu len giao dien.
    expect(widget, contains('Stack(children: [smoke, widget.child])'));
    expect(widget, contains('kSmokeLoopSeconds = 120'));
    expect(widget, contains('IgnorePointer'));
    expect(widget, contains('Gradient.radial'));
    // Khong lop phu mong toan man o painter du phong.
    expect(widget, isNot(contains('0.02 * intensity')));
    expect(widget.toLowerCase(), isNot(contains('stroke')));
    // Khong overlay khoi toan app o main.
    expect(mainSource, isNot(contains('SmokeParticleEffect')));
    // Man trai bai: nen ban ngoai, khoi giua, noi dung trong.
    expect(reading,
        contains('_buildTableBackground(prefs, SmokeParticleEffect'));
    expect(pubspec, contains('  shaders:')); expect(pubspec, contains('    - lib/presentation/widgets/shaders/mist.frag')); final home = File('lib/presentation/screens/home_screen.dart').readAsStringSync(); expect(home, contains('table_bare_wood.png')); expect(home, isNot(contains('withOpacity(isDesktop ? 0.82'))); expect(home, contains('errorBuilder')); final cardImage = File('lib/presentation/widgets/tarot_card_image.dart').readAsStringSync(); expect(cardImage, contains("assets/images/")); expect(cardImage, isNot(contains('color: Colors.black')));
  });

  testWidgets('app khoi dong duoc', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const TarotDeskApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(TarotDeskApp), findsOneWidget);
  });
}
