import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tarot_desk_flutter/data/datasources/tarotdesk_api_service.dart';

void main() {
  test('default service is shared (keep-alive + cache)', () {
    expect(identical(TarotdeskApiService(), TarotdeskApiService()), isTrue);
  });
  test('catalogue GETs are cached and concurrent calls collapse', () async {
    var calls = 0;
    final api = TarotdeskApiService(
      client: MockClient((request) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return http.Response('{"decks":[],"books":[]}', 200);
      }),
    );
    await Future.wait([
      api.listSharedDeckMetas(null),
      api.listSharedDeckMetas(null),
    ]);
    await api.listSharedDeckMetas(null);
    expect(calls, 1);
    await api.listStoreBooks(null);
    await api.listStoreBooks(null);
    expect(calls, 2);
    api.clearCache();
    await api.listSharedDeckMetas(null);
    expect(calls, 3);
  });
}
