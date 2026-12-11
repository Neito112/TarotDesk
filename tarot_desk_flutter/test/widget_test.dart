import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_desk_flutter/main.dart';

void main() {
  test('gate khoi the tich tan deu, khong vet khong soi', () {
    final shader =
        File('lib/presentation/widgets/shaders/mist.frag').readAsStringSync();
    final widget = File('lib/presentation/widgets/smoke_particle_effect.dart')
        .readAsStringSync();
    final mainSource = File('lib/main.dart').readAsStringSync();
    final pubspec = File('pubspec.yaml').readAsStringSync();

    // Shader phai la truong mat do FBM dang huong qua domain warp hai
    // lop: khoi mem loang mo, khong co ham ve vet nao.
    expect(shader, contains('float fbm'));
    expect(shader, contains('float valueNoise'));
    expect(shader, contains('warpA'));
    expect(shader, contains('warpB'));
    expect(shader, contains('vec2 p = vec2(uv.x * aspect, uv.y);'));
    // Chuyen dong chi theo sin/cos pha va boi so nguyen: lap lien mach.
    expect(shader, contains('cos(uPhase)'));
    expect(shader, contains('sin(2.0 * uPhase'));
    // Tran alpha thap: 0.85 * (0.035 + 0.20) = 0.20, khong che la/chu.
    expect(shader, contains('kAlphaFloor = 0.012'));
    expect(shader, contains('kAlphaRange = 0.26'));
    // Cam moi dau vet cua huong cu: vet soi, mo mep/day tao mang tinh.
    final shaderLower = shader.toLowerCase();
    expect(shaderLower, isNot(contains('wisp')));
    expect(shaderLower, isNot(contains('edgefade')));
    expect(shaderLower, isNot(contains('bottomfade')));
    expect(shaderLower, isNot(contains('vignette(')));

    // Widget: pha lap 120 giay, du phong bang khoi gradient radial mem,
    // tuyet doi khong ve duong/net.
    expect(widget, contains('kSmokeLoopSeconds = 120'));
    expect(widget, contains('Gradient.radial'));
    expect(widget, contains('drawCircle'));
    expect(widget, contains('enableSmoke = true'));
    expect(widget, contains('IgnorePointer'));
    expect(widget, isNot(contains('drawPath')));
    expect(widget, isNot(contains('PaintingStyle.stroke')));
    expect(widget, isNot(contains('StrokeCap')));
    expect(widget.toLowerCase(), isNot(contains('wisp')));

    // Lop phu van bat o main voi intensity 0.85 va shader van dang ky.
    expect(mainSource, contains('SmokeParticleEffect'));
    expect(mainSource, contains('0.85'));
    expect(pubspec, contains('mist.frag'));
  });

  testWidgets('app khoi dong duoc', (tester) async {
    await tester.pumpWidget(const TarotDeskApp());
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(TarotDeskApp), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
