import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:vlogger_app/core/errors/failures.dart';
import 'package:vlogger_app/data/repositories/obd_repository_impl.dart';
import 'package:vlogger_app/domain/entities/connection_state.dart';
import 'package:vlogger_app/domain/entities/dtc.dart';
import 'package:vlogger_app/domain/repositories/bluetooth_repository.dart';

/// Mock Bluetooth repository for testing OBD operations.
class MockBluetoothRepository implements BluetoothRepository {
  bool _isConnected;
  String? _nextResponse;
  Failure? _nextFailure;

  MockBluetoothRepository({bool connected = true})
      : _isConnected = connected;

  /// Set the next response that sendCommand will return.
  void setNextResponse(String response) {
    _nextResponse = response;
    _nextFailure = null;
  }

  /// Set the next failure that sendCommand will return.
  void setNextFailure(Failure failure) {
    _nextFailure = failure;
    _nextResponse = null;
  }

  void setConnected(bool connected) {
    _isConnected = connected;
  }

  @override
  bool get isConnected => _isConnected;

  @override
  Stream<BtConnectionState> get connectionState =>
      Stream.value(BtConnectionState.connected);

  @override
  Future<Either<Failure, List<({String name, String address})>>>
      discoverDevices() async {
    return const Right([]);
  }

  @override
  Future<Either<Failure, void>> connect(String address) async {
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> disconnect() async {
    return const Right(null);
  }

  @override
  Future<Either<Failure, String>> sendCommand(String command) async {
    if (_nextFailure != null) {
      return Left(_nextFailure!);
    }
    return Right(_nextResponse ?? 'NO DATA');
  }
}

void main() {
  late MockBluetoothRepository mockBtRepo;
  late ObdRepositoryImpl obdRepo;

  setUp(() {
    mockBtRepo = MockBluetoothRepository(connected: true);
    obdRepo = ObdRepositoryImpl(mockBtRepo);
  });

  group('readStoredDtcs', () {
    test('returns DTCs when ECU has stored codes', () async {
      // P0133 + P0420
      mockBtRepo.setNextResponse('430133042000');

      final result = await obdRepo.readStoredDtcs();

      expect(result.isRight(), isTrue);
      final dtcs = result.getOrElse((_) => []);
      expect(dtcs.length, 2);
      expect(dtcs[0].code, 'P0133');
      expect(dtcs[0].status, DtcStatus.stored);
      expect(dtcs[1].code, 'P0420');
    });

    test('returns empty list when no DTCs stored', () async {
      mockBtRepo.setNextResponse('NO DATA');

      final result = await obdRepo.readStoredDtcs();

      expect(result.isRight(), isTrue);
      final dtcs = result.getOrElse((_) => []);
      expect(dtcs, isEmpty);
    });

    test('returns failure when not connected', () async {
      mockBtRepo.setConnected(false);

      final result = await obdRepo.readStoredDtcs();

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, isA<Failure>()),
        (_) => fail('Expected failure'),
      );
    });

    test('returns failure on Bluetooth communication error', () async {
      mockBtRepo.setNextFailure(
        const Failure.bluetooth(message: 'Connection lost'),
      );

      final result = await obdRepo.readStoredDtcs();

      expect(result.isLeft(), isTrue);
    });

    test('returns failure on ELM327 error response', () async {
      mockBtRepo.setNextResponse('UNABLE TO CONNECT');

      final result = await obdRepo.readStoredDtcs();

      expect(result.isLeft(), isTrue);
    });
  });

  group('readPendingDtcs', () {
    test('returns pending DTCs from Mode 07 response', () async {
      mockBtRepo.setNextResponse('470171000000');

      final result = await obdRepo.readPendingDtcs();

      expect(result.isRight(), isTrue);
      final dtcs = result.getOrElse((_) => []);
      expect(dtcs.length, 1);
      expect(dtcs[0].code, 'P0171');
      expect(dtcs[0].status, DtcStatus.pending);
    });

    test('returns empty list when no pending DTCs', () async {
      mockBtRepo.setNextResponse('NO DATA');

      final result = await obdRepo.readPendingDtcs();

      expect(result.isRight(), isTrue);
      final dtcs = result.getOrElse((_) => []);
      expect(dtcs, isEmpty);
    });

    test('returns failure when not connected', () async {
      mockBtRepo.setConnected(false);

      final result = await obdRepo.readPendingDtcs();

      expect(result.isLeft(), isTrue);
    });
  });

  group('clearDtcs', () {
    test('succeeds when ECU confirms clear', () async {
      mockBtRepo.setNextResponse('44');

      final result = await obdRepo.clearDtcs();

      expect(result.isRight(), isTrue);
    });

    test('succeeds with trailing response data', () async {
      mockBtRepo.setNextResponse('44\r\n>');

      final result = await obdRepo.clearDtcs();

      expect(result.isRight(), isTrue);
    });

    test('fails when ECU does not confirm clear', () async {
      mockBtRepo.setNextResponse('NO DATA');

      final result = await obdRepo.clearDtcs();

      expect(result.isLeft(), isTrue);
    });

    test('fails when not connected', () async {
      mockBtRepo.setConnected(false);

      final result = await obdRepo.clearDtcs();

      expect(result.isLeft(), isTrue);
    });

    test('fails on communication error', () async {
      mockBtRepo.setNextFailure(
        const Failure.bluetooth(message: 'Timeout'),
      );

      final result = await obdRepo.clearDtcs();

      expect(result.isLeft(), isTrue);
    });

    test('fails on ELM327 error response', () async {
      mockBtRepo.setNextResponse('BUS INIT: ...ERROR');

      final result = await obdRepo.clearDtcs();

      expect(result.isLeft(), isTrue);
    });
  });

  group('full DTC read/clear workflow', () {
    test('read then clear then read shows no DTCs', () async {
      // Step 1: Read stored DTCs — find P0133
      mockBtRepo.setNextResponse('430133000000');
      final readResult1 = await obdRepo.readStoredDtcs();
      expect(readResult1.isRight(), isTrue);
      expect(readResult1.getOrElse((_) => []).length, 1);

      // Step 2: Clear DTCs
      mockBtRepo.setNextResponse('44');
      final clearResult = await obdRepo.clearDtcs();
      expect(clearResult.isRight(), isTrue);

      // Step 3: Read again — no DTCs
      mockBtRepo.setNextResponse('NO DATA');
      final readResult2 = await obdRepo.readStoredDtcs();
      expect(readResult2.isRight(), isTrue);
      expect(readResult2.getOrElse((_) => []), isEmpty);
    });
  });
}
