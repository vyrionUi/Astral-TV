import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/features/companion/companion_wire.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('HMAC wire proof matches published SHA256 vector', () {
    expect(
      companionProof('key', 'The quick brown fox jumps over the lazy dog'),
      'f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8',
    );
    expect(companionProofMatches('abc', 'abc'), isTrue);
    expect(companionProofMatches('abc', 'ab'), isFalse);
  });

  group('pairing proof v2', () {
    // Shared cross-check vector: CompanionProtocolTest.kt pins the same
    // inputs and outputs, so Kotlin and Dart compute byte-identical proofs.
    final nonce = '0123456789abcdef' * 4;
    final tvKey = '04${'11' * 64}';
    final phoneKey = '04${'22' * 64}';
    const clientId = 'pairing-vector-client-01';
    String proof({
      String secret = '123456',
      String label = 'phone',
      String mode = 'pin',
      String? n,
      String? tv,
      String? phone,
    }) => companionPairingProof(
      secret,
      label: label,
      mode: mode,
      nonce: n ?? nonce,
      tvKey: tv ?? tvKey,
      clientKey: phone ?? phoneKey,
      clientId: clientId,
    );

    test('matches the vector shared with the Kotlin receiver', () {
      expect(
        companionTranscript(
          label: 'phone',
          mode: 'pin',
          nonce: nonce,
          tvKey: tvKey,
          clientKey: phoneKey,
          clientId: clientId,
        ),
        'zangetsu-pair-v2|phone|pin|$nonce|$tvKey|$phoneKey|$clientId',
      );
      expect(
        proof(),
        '628d73ebfb5474bcd555fd5af1286b05f59642ce69bda36677a9a4d120a9c5ff',
      );
      expect(
        proof(label: 'tv'),
        '155534e70efa0388888ddd71d2eb3eb77515676b322035abcf52348fdc043317',
      );
      expect(
        proof(secret: 'tok', mode: 'remembered', phone: ''),
        '0d876c464033436d89b41ff45db5254cdef445f66f483baebc34e7f0b9873661',
      );
      expect(
        proof(phone: '04${'33' * 64}'),
        'db4a0a70dcb4805f078cd13fef5e7819ea066706e008dcf181c84646d98c116d',
      );
    });

    test('binds both keys, the nonce, the code and the role', () {
      final good = proof();
      final swapped = '04${'33' * 64}';
      for (final other in [
        proof(phone: swapped),
        proof(tv: swapped),
        proof(n: 'f' * 64),
        proof(secret: '654321'),
        proof(label: 'tv'),
        // The old nonce-only proof no longer counts.
        companionProof('123456', nonce),
      ]) {
        expect(companionProofMatches(good, other), isFalse);
      }
    });
  });
  test('fragmented frames and sequential commands preserve IDs', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final accepted = server.first;
    final client = CompanionWire(
      await Socket.connect('127.0.0.1', server.port),
    );
    final socket = await accepted;
    final receiver = CompanionWire(socket);
    addTearDown(() async {
      client.close();
      receiver.close();
      await server.close();
    });
    socket.add(utf8.encode('{"hello":'));
    await socket.flush();
    socket.add(utf8.encode('true}\n'));
    expect(await client.read(), {'hello': true});
    final one = client.exchange({'action': 'next'});
    final two = client.exchange({'action': 'state'});
    final first = await receiver.read();
    expect(first, {'action': 'next', 'id': 1});
    receiver.send({'id': 1, 'ok': true});
    final second = await receiver.read();
    expect(second, {'action': 'state', 'id': 2});
    receiver.send({'id': 2, 'active': true});
    expect((await one)['ok'], isTrue);
    expect((await two)['active'], isTrue);
  });
  test(
    'wrong response ID closes transport without replaying the command',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final accepted = server.first;
      final client = CompanionWire(
        await Socket.connect('127.0.0.1', server.port),
      );
      final receiver = CompanionWire(await accepted);
      addTearDown(() async {
        client.close();
        receiver.close();
        await server.close();
      });
      final result = client.exchange({'action': 'next'});
      final failure = expectLater(result, throwsStateError);
      await receiver.read();
      receiver.send({'id': 99});
      await failure;
      expect(client.alive, isFalse);
      await expectLater(client.exchange({'action': 'next'}), throwsStateError);
    },
  );
  test('oversized frame is rejected before JSON decoding', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final accepted = server.first;
    final client = CompanionWire(
      await Socket.connect('127.0.0.1', server.port),
    );
    final socket = await accepted;
    addTearDown(() async {
      client.close();
      socket.destroy();
      await server.close();
    });
    final failure = expectLater(client.read(), throwsFormatException);
    socket.add(List.filled(companionReplyLimit + 1, 65));
    await failure;
    expect(client.alive, isFalse);
  });
  test('pairing key matches an OpenSSL P-256 ECDH vector', () {
    // Generated with Node's crypto.createECDH('prime256v1'), the same
    // uncompressed-point and X-coordinate format the Kotlin receiver uses.
    final a = CompanionKey.fromPrivateHex(
      '35543e7cc5811f3aa406d1456eeedb4832f33f348c9e3500d4cff8d12e4f8936',
    );
    expect(
      a.publicHex,
      '04230d2243c5cebb467adc5e652f909ef7099dc746d703424fcfca0e56e3b3c7d3'
      'b5291ae49c5a6f7928465493173f3b0d29619343e8759f029b469eb55a40faae',
    );
    final shared = a.shared(
      '0454afffe997b2725d1ec2410454eee6bfb4609876401fe44a2da5ff42bdc63d2f'
      '7d39204e8a750ee22507e9e270a691e1f212f658c4e8c4adab5be01bb55af35e',
    );
    expect(
      shared,
      '97924e3a767153b644bd1ded26dfe753fd131b024c1f197adedfb9e11625f2f3',
    );
    expect(
      companionPairingToken(shared, 'n0nce', 'client-0123456789abcdef'),
      '21e28a2bc0e00ae7af60a500c8be22a87201304b975343b566b1bd1da35cb2fd',
    );
    final b = CompanionKey.generate();
    expect(a.shared(b.publicHex), b.shared(a.publicHex));
    // A point off the curve is refused.
    expect(() => a.shared('04${'1' * 128}'), throwsA(isA<FormatException>()));
  });
}
