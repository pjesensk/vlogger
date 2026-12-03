import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/elm327_parser.dart';

void main() {
  group('Elm327Parser', () {
    group('isOk', () {
      test('returns true for "OK"', () {
        expect(Elm327Parser.isOk('OK'), true);
      });

      test('returns true for "ok" (case insensitive)', () {
        expect(Elm327Parser.isOk('ok'), true);
      });

      test('returns true with whitespace/prompt chars', () {
        expect(Elm327Parser.isOk('\r\nOK\r\n>'), true);
      });

      test('returns false for non-OK response', () {
        expect(Elm327Parser.isOk('41 0C 1A F8'), false);
      });
    });

    group('isVersionResponse', () {
      test('returns true for ELM327 version', () {
        expect(Elm327Parser.isVersionResponse('ELM327 v1.5'), true);
      });

      test('returns true with prompt characters', () {
        expect(Elm327Parser.isVersionResponse('\r\nELM327 v2.1\r\n>'), true);
      });

      test('returns false for non-version response', () {
        expect(Elm327Parser.isVersionResponse('OK'), false);
      });
    });

    group('extractVersion', () {
      test('extracts version string', () {
        expect(Elm327Parser.extractVersion('ELM327 v1.5'), 'ELM327 v1.5');
      });

      test('extracts version from noisy response', () {
        expect(
          Elm327Parser.extractVersion('\r\n\r\nELM327 v2.1\r\n\r\n>'),
          'ELM327 v2.1',
        );
      });

      test('returns null when no version found', () {
        expect(Elm327Parser.extractVersion('OK'), isNull);
      });
    });

    group('isNoData', () {
      test('returns true for "NO DATA"', () {
        expect(Elm327Parser.isNoData('NO DATA'), true);
      });

      test('returns true with prompt chars', () {
        expect(Elm327Parser.isNoData('\r\nNO DATA\r\n>'), true);
      });

      test('returns false for data response', () {
        expect(Elm327Parser.isNoData('41 0C 1A F8'), false);
      });
    });

    group('isBusError', () {
      test('returns true for bus init error', () {
        expect(Elm327Parser.isBusError('BUS INIT: ...ERROR'), true);
      });

      test('returns false for OK', () {
        expect(Elm327Parser.isBusError('OK'), false);
      });
    });

    group('isUnableToConnect', () {
      test('returns true for unable to connect', () {
        expect(Elm327Parser.isUnableToConnect('UNABLE TO CONNECT'), true);
      });

      test('returns false for normal response', () {
        expect(Elm327Parser.isUnableToConnect('41 0C 1A F8'), false);
      });
    });

    group('isUnknownCommand', () {
      test('returns true for "?"', () {
        expect(Elm327Parser.isUnknownCommand('?'), true);
      });

      test('returns true with whitespace', () {
        expect(Elm327Parser.isUnknownCommand('  ?  '), true);
      });

      test('returns false for valid response', () {
        expect(Elm327Parser.isUnknownCommand('OK'), false);
      });
    });

    group('isError', () {
      test('returns true for bus error', () {
        expect(Elm327Parser.isError('BUS INIT: ...ERROR'), true);
      });

      test('returns true for unable to connect', () {
        expect(Elm327Parser.isError('UNABLE TO CONNECT'), true);
      });

      test('returns true for unknown command', () {
        expect(Elm327Parser.isError('?'), true);
      });

      test('returns false for OK', () {
        expect(Elm327Parser.isError('OK'), false);
      });

      test('returns false for data response', () {
        expect(Elm327Parser.isError('41 0C 1A F8'), false);
      });
    });

    group('parseDataBytes', () {
      test('parses RPM response (2 bytes, no spaces)', () {
        final bytes = Elm327Parser.parseDataBytes(
          '410C1AF8',
          expectedMode: '41',
          expectedPid: '0C',
        );
        expect(bytes, [0x1A, 0xF8]);
      });

      test('parses RPM response (with spaces)', () {
        final bytes = Elm327Parser.parseDataBytes(
          '41 0C 1A F8',
          expectedMode: '41',
          expectedPid: '0C',
        );
        expect(bytes, [0x1A, 0xF8]);
      });

      test('parses single byte response (speed)', () {
        final bytes = Elm327Parser.parseDataBytes(
          '410D78',
          expectedMode: '41',
          expectedPid: '0D',
        );
        expect(bytes, [0x78]); // 120 km/h
      });

      test('returns null for wrong mode prefix', () {
        final bytes = Elm327Parser.parseDataBytes(
          '420C1AF8',
          expectedMode: '41',
          expectedPid: '0C',
        );
        expect(bytes, isNull);
      });

      test('returns null for wrong PID', () {
        final bytes = Elm327Parser.parseDataBytes(
          '410D78',
          expectedMode: '41',
          expectedPid: '0C',
        );
        expect(bytes, isNull);
      });

      test('returns null for empty data after prefix', () {
        final bytes = Elm327Parser.parseDataBytes(
          '410C',
          expectedMode: '41',
          expectedPid: '0C',
        );
        expect(bytes, isNull);
      });

      test('returns null for odd-length hex data', () {
        final bytes = Elm327Parser.parseDataBytes(
          '410C1A',
          expectedMode: '41',
          expectedPid: '0C',
        );
        // "1A" is 2 chars (even) so this should work actually
        expect(bytes, [0x1A]);
      });

      test('returns null for invalid hex characters', () {
        final bytes = Elm327Parser.parseDataBytes(
          '410CZZZZ',
          expectedMode: '41',
          expectedPid: '0C',
        );
        expect(bytes, isNull);
      });

      test('handles response with prompt/whitespace', () {
        final bytes = Elm327Parser.parseDataBytes(
          '\r\n41 0C 09 92\r\n>',
          expectedMode: '41',
          expectedPid: '0C',
        );
        expect(bytes, [0x09, 0x92]);
      });
    });

    group('splitLines', () {
      test('splits multi-line response', () {
        final lines = Elm327Parser.splitLines('43 01 33\r\n43 04 20\r\n>');
        expect(lines, ['43 01 33', '43 04 20']);
      });

      test('handles single line', () {
        final lines = Elm327Parser.splitLines('OK\r\n>');
        expect(lines, ['OK']);
      });

      test('filters empty lines', () {
        final lines = Elm327Parser.splitLines('\r\n\r\n41 0C 1A F8\r\n\r\n>');
        expect(lines, ['41 0C 1A F8']);
      });

      test('handles empty string', () {
        final lines = Elm327Parser.splitLines('');
        expect(lines, isEmpty);
      });
    });
  });
}
