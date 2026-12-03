import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/playback/playback_prefs.dart';

/// The EXACT expression `resolveHwdec` replaced, which named Android's decoder
/// on every platform. Kept here so "Android is unchanged" is checked against
/// the old code rather than against a restatement of the new code.
String legacyHwdec({required String choice, required String videoOutput}) {
  if (videoOutput == 'mediacodec_embed') return 'mediacodec';
  switch (choice) {
    case 'direct':
      return 'mediacodec';
    case 'sw':
      return 'no';
    case 'auto':
      return 'auto-safe';
    case 'copy':
    default:
      return 'mediacodec-copy';
  }
}

/// Every stored value `videoDecoder` can return, including a junk one to prove
/// the default arm still behaves.
const choices = ['copy', 'direct', 'sw', 'auto', 'something-unknown'];
const outputs = ['auto', 'gpu', 'gpu-next', 'mediacodec_embed'];

void main() {
  group('Android is byte-identical to before', () {
    test('every choice x videoOutput matches the old expression', () {
      for (final c in choices) {
        for (final o in outputs) {
          expect(
            resolveHwdec(
              choice: c,
              videoOutput: o,
              platform: DecoderPlatform.android,
            ),
            legacyHwdec(choice: c, videoOutput: o),
            reason: 'Android diverged for choice=$c videoOutput=$o',
          );
        }
      }
    });

    test('mediacodec_embed still wins over the decoder pick', () {
      expect(
        resolveHwdec(
          choice: 'sw',
          videoOutput: 'mediacodec_embed',
          platform: DecoderPlatform.android,
        ),
        'mediacodec',
        reason: 'the renderer override must still come first',
      );
    });
  });

  group('no platform is ever handed another platform decoder', () {
    const forbidden = {
      DecoderPlatform.android: ['videotoolbox', 'd3d11va', 'vaapi'],
      DecoderPlatform.windows: ['mediacodec', 'videotoolbox', 'vaapi'],
      DecoderPlatform.linux: ['mediacodec', 'videotoolbox', 'd3d11va'],
      DecoderPlatform.other: ['mediacodec', 'videotoolbox', 'd3d11va', 'vaapi'],
    };

    test('across every platform x choice x videoOutput', () {
      for (final entry in forbidden.entries) {
        for (final c in choices) {
          for (final o in outputs) {
            final got = resolveHwdec(
              choice: c,
              videoOutput: o,
              platform: entry.key,
            );
            for (final bad in entry.value) {
              expect(
                got.contains(bad),
                isFalse,
                reason:
                    '${entry.key.name} got "$got" (contains "$bad") '
                    'for choice=$c videoOutput=$o',
              );
            }
          }
        }
      }
    });

    test('every platform returns a non-empty value for every choice', () {
      for (final p in DecoderPlatform.values) {
        for (final c in choices) {
          expect(
            resolveHwdec(choice: c, videoOutput: 'auto', platform: p),
            isNotEmpty,
            reason: '${p.name} returned nothing for choice=$c',
          );
        }
      }
    });
  });
}
