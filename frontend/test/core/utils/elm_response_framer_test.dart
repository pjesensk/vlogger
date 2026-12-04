/// Tests for ElmResponseFramer — shared BLE/TCP response framing and cleanup.
///
/// Covers: elm_response_framer.dart
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vlogger_app/core/utils/elm_response_framer.dart';

void main() {
  late ElmResponseFramer framer;

  setUp(() => framer = ElmResponseFramer());

  group('add', () {
    test('emits nothing until the prompt arrives', () {
      expect(framer.add('41 0C 0B'), isEmpty);
      expect(framer.add(' F4\r'), isEmpty);
      expect(framer.add('\r>'), ['41 0C 0B F4']);
    });

    test('emits one response per prompt in a single chunk', () {
      expect(framer.add('OK\r\r>41 0D 00\r\r>'), ['OK', '41 0D 00']);
    });

    test('keeps text after the last prompt for the next chunk', () {
      expect(framer.add('OK\r\r>41 0D'), ['OK']);
      expect(framer.add(' 00\r\r>'), ['41 0D 00']);
    });

    test('ignores empty responses (bare prompt)', () {
      expect(framer.add('>'), isEmpty);
      expect(framer.add('\r\r>'), isEmpty);
    });

    test('clear discards a partial response', () {
      framer.add('41 0C');
      framer.clear();
      expect(framer.add('OK\r\r>'), ['OK']);
    });

    test('strips the SEARCHING banner before the first answer', () {
      expect(framer.add('SEARCHING...\r41 0C 0B F4\r\r>'), ['41 0C 0B F4']);
    });

    test('keeps the DTC count byte untouched', () {
      expect(framer.add('43 02 03 00 01 71\r\r>'), ['43 02 03 00 01 71']);
    });
  });

  group('stripEcho', () {
    test('single line is returned as is', () {
      expect(ElmResponseFramer.stripEcho('41 05 7A'), '41 05 7A');
    });

    test('empty input is returned as is', () {
      expect(ElmResponseFramer.stripEcho(''), '');
    });

    test('drops an echoed command before data', () {
      expect(ElmResponseFramer.stripEcho('0105\r41 05 7A'), '41 05 7A');
    });

    test('drops trailing STOPPED after valid data', () {
      expect(ElmResponseFramer.stripEcho('410C0000\rSTOPPED'), '410C0000');
    });

    test('recognises Mode 22 responses', () {
      expect(
        ElmResponseFramer.stripEcho('222C01\r62 2C 01 12 34'),
        '62 2C 01 12 34',
      );
    });

    test('recognises status answers after an echo', () {
      expect(ElmResponseFramer.stripEcho('ATE0\rOK'), 'OK');
      expect(ElmResponseFramer.stripEcho('01FF\rNO DATA'), 'NO DATA');
      expect(ElmResponseFramer.stripEcho('ATI\rELM327 v1.5'), 'ELM327 v1.5');
      expect(ElmResponseFramer.stripEcho('FOO\r?'), '?');
      expect(
        ElmResponseFramer.stripEcho('0100\rUNABLE TO CONNECT'),
        'UNABLE TO CONNECT',
      );
    });

    test('falls back to the first non-echo, non-STOPPED line', () {
      expect(ElmResponseFramer.stripEcho('STOPPED\rBUS BUSY'), 'BUS BUSY');
    });

    test('falls back to the first line when everything looks like noise', () {
      expect(ElmResponseFramer.stripEcho('STOPPED\rATZ'), 'STOPPED');
    });
  });
}
